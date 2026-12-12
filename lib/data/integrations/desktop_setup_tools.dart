import 'dart:ffi';
import 'dart:io';

import '../../domains/settings/git_diagnostics.dart';
import '../../features/setup/setup_tools.dart';
import 'desktop_git_diagnostics.dart';
import '../git/git_cli.dart';
import '../ssh/ssh_environment.dart';
import 'desktop_workspace_release.dart';
import 'setup_release_installer.dart';

final class DesktopSetupTools implements SetupTools, GitDiagnostics {
  const DesktopSetupTools(this.git);

  final GitCli git;

  @override
  Future<SetupStatus> check() async {
    final sshCheck = SshEnvironmentProbe(git).inspect();
    final gitVersion = await git.installedVersion();
    final managerVersion = gitVersion == null
        ? null
        : await git.credentialManagerVersion();
    final ssh = await sshCheck;
    final agentStatus = switch (ssh.agent) {
      SshAgentStatus.available => 'SSH agent available',
      SshAgentStatus.empty => 'SSH agent has no loaded keys',
      SshAgentStatus.unavailable => 'SSH agent unavailable',
    };
    return {
      SetupTool.git: gitVersion,
      SetupTool.ssh: ssh.usesCustomGitCommand
          ? 'Git uses a custom SSH command'
          : ssh.version == null
          ? null
          : '${ssh.version} · $agentStatus',
      SetupTool.manager: managerVersion,
      if (Platform.isLinux)
        SetupTool.credentialStore:
            managerVersion != null &&
                await git.credentialStore() != null &&
                await _hasSecretService()
            ? 'Secret Service'
            : null,
    };
  }

  @override
  Future<List<GitDiagnostic>> inspectGit({String? directory}) =>
      inspectDesktopGit(git, directory: directory);

  String? get _brew {
    for (final path in ['/opt/homebrew/bin/brew', '/usr/local/bin/brew']) {
      if (File(path).existsSync()) return path;
    }
    return null;
  }

  @override
  bool canInstall(SetupTool tool) => switch (tool) {
    SetupTool.git => Platform.isMacOS || Platform.isWindows || Platform.isLinux,
    SetupTool.manager => const {
      Abi.macosArm64,
      Abi.macosX64,
      Abi.windowsArm64,
      Abi.windowsX64,
      Abi.linuxArm64,
      Abi.linuxX64,
    }.contains(Abi.current()),
    SetupTool.ssh => false,
    SetupTool.credentialStore => Platform.isLinux,
  };

  @override
  Future<void> install(SetupTool tool) async {
    if (!canInstall(tool)) throw StateError('Use the official instructions.');
    if (Platform.isWindows) {
      // Git for Windows also installs GCM where the bundled Git can find it.
      await withSetupReleaseInstaller(
        Abi.current() == Abi.windowsArm64
            ? SetupInstallerTarget.windowsArm64
            : SetupInstallerTarget.windowsX64,
        _runWindowsInstaller,
      );
    } else if (tool == SetupTool.git && Platform.isMacOS) {
      if (_brew case final brew?) {
        await _run(brew, ['install', 'git']);
      } else {
        await _run('/usr/bin/xcode-select', ['--install']);
      }
    } else if (tool == SetupTool.git) {
      await _installLinuxPackage('git');
    } else if (tool == SetupTool.credentialStore) {
      if (!await _hasSecretService()) {
        await _installLinuxPackage('gnome-keyring');
      }
      if (!await _hasSecretService()) {
        throw StateError(
          'Restart your desktop session to start the Linux credential store.',
        );
      }
      await git.configureLinuxCredentialStore();
    } else {
      await _installManager();
    }
  }

  Future<void> _runWindowsInstaller(File file) {
    final systemRoot = Platform.environment['SystemRoot'] ?? r'C:\Windows';
    return _run(
      '$systemRoot/System32/WindowsPowerShell/v1.0/powershell.exe',
      [
        '-NoProfile',
        '-NonInteractive',
        '-Command',
        r'''$ErrorActionPreference = 'Stop'; $installer = Start-Process -FilePath $env:GIT_WORKSPACE_INSTALLER -Wait -PassThru; exit $installer.ExitCode''',
      ],
      environment: {'GIT_WORKSPACE_INSTALLER': file.path},
    );
  }

  Future<void> _installManager() async {
    if (Platform.isMacOS) {
      await withSetupReleaseInstaller(
        Abi.current() == Abi.macosArm64
            ? SetupInstallerTarget.macosArm64
            : SetupInstallerTarget.macosX64,
        (file) => _run('/usr/bin/open', ['-W', '-a', 'Installer', file.path]),
      );
      return;
    }
    await withSetupReleaseInstaller(
      Abi.current() == Abi.linuxArm64
          ? SetupInstallerTarget.linuxArm64
          : SetupInstallerTarget.linuxX64,
      _installLinuxManager,
    );
  }

  Future<void> _installLinuxManager(File archive) async {
    final directory = GitCli.managedCredentialManagerDirectory;
    await directory.parent.create(recursive: true);
    final staging = await directory.parent.createTemp('.gcm-install-');
    try {
      final install = await Directory('${staging.path}/install').create();
      await _run('/usr/bin/tar', [
        '--extract',
        '--gzip',
        '--no-same-permissions',
        '--no-same-owner',
        '--file',
        archive.path,
        '--directory',
        install.path,
      ]);
      await _run('${install.path}/git-credential-manager', ['--version']);
      Directory? backup;
      if (await directory.exists()) {
        backup = await directory.rename('${staging.path}/previous');
      }
      try {
        await install.rename(directory.path);
      } catch (_) {
        if (backup != null) await backup.rename(directory.path);
        rethrow;
      }
    } finally {
      await staging.delete(recursive: true);
    }
  }

  Future<void> _installLinuxPackage(String package) async {
    if (File('/usr/bin/pkcon').existsSync()) {
      try {
        await _run('/usr/bin/pkcon', ['install', '--noninteractive', package]);
        return;
      } on StateError {
        // Some desktops ship PackageKit without a working backend.
      }
    }
    for (final (command, args) in [
      ('/usr/bin/apt-get', ['install', '-y']),
      ('/usr/bin/dnf', ['install', '-y']),
      ('/usr/bin/zypper', ['--non-interactive', 'install']),
      ('/usr/bin/pacman', ['-S', '--needed', '--noconfirm']),
      ('/sbin/apk', ['add']),
    ]) {
      if (File(command).existsSync() && File('/usr/bin/pkexec').existsSync()) {
        await _run('/usr/bin/pkexec', [command, ...args, package]);
        return;
      }
    }
    throw StateError(
      'Open the official instructions for your Linux distribution.',
    );
  }

  Future<bool> _hasSecretService() async {
    try {
      await _run('/usr/bin/gdbus', [
        'call',
        '--session',
        '--timeout',
        '8',
        '--dest',
        'org.freedesktop.secrets',
        '--object-path',
        '/org/freedesktop/secrets',
        '--method',
        'org.freedesktop.DBus.Peer.Ping',
      ]);
      return true;
    } on StateError {
      return false;
    }
  }

  Future<void> _run(
    String executable,
    List<String> args, {
    Map<String, String>? environment,
  }) async {
    try {
      final result = await Process.run(
        executable,
        args,
        workingDirectory: Directory.systemTemp.path,
        environment: environment,
      );
      if (result.exitCode == 0) return;
    } on ProcessException {
      // A required platform command may be unavailable.
    }
    throw StateError(
      'Installation did not complete. Open the official instructions and recheck.',
    );
  }

  @override
  Future<void> openInstructions(SetupTool tool) =>
      openDesktopUrl(switch (tool) {
        SetupTool.git => Uri.https('git-scm.com', '/install/'),
        SetupTool.manager when Platform.isLinux => Uri.https(
          'github.com',
          '/git-ecosystem/git-credential-manager/blob/main/docs/install.md',
          null,
        ).replace(fragment: 'linux'),
        SetupTool.manager => Uri.https(
          'github.com',
          '/git-ecosystem/git-credential-manager/releases/latest',
        ),
        SetupTool.ssh => Uri.parse(
          Platform.isWindows
              ? 'https://learn.microsoft.com/en-us/windows-server/administration/openssh/openssh_install_firstuse'
              : 'https://www.openssh.com/',
        ),
        SetupTool.credentialStore => Uri.https(
          'github.com',
          '/git-ecosystem/git-credential-manager/blob/main/docs/credstores.md',
        ),
      });
}
