import 'dart:async';
import 'dart:io';

import '../../domains/accounts/models/ssh_identity.dart';
import '../../domains/repositories/models/git_failure.dart';
import '../git/git_cli.dart';

enum SshAgentStatus { available, empty, unavailable }

typedef SshEnvironment = ({
  String? executable,
  String? version,
  SshAgentStatus agent,
  String? directory,
  bool hasConfig,
  Set<String> keyTypes,
  bool usesCustomGitCommand,
});

final class SshEnvironmentProbe {
  const SshEnvironmentProbe(this.git, {this.environment});

  final GitCli git;
  final Map<String, String>? environment;

  Map<String, String> get _env => environment ?? Platform.environment;

  Future<SshEnvironment> inspect() async {
    final directory = _sshDirectory;
    final hasConfig =
        directory != null && await File('$directory/config').exists();
    final overriddenCommand = await _hasCustomGitCommand();
    final ssh = await _locate(
      'ssh',
      override: overriddenCommand ? null : _env['GIT_SSH'],
    );
    final versionOutput = ssh == null ? null : await _run(ssh, ['-V']);
    final versionText = versionOutput == null
        ? null
        : RegExp(r'OpenSSH[^\r\n]*')
              .firstMatch('${versionOutput.stdout}\n${versionOutput.stderr}')
              ?.group(0);
    final keys = versionText == null ? null : await _run(ssh!, ['-Q', 'key']);
    final sshAdd = versionText == null
        ? null
        : await _locate('ssh-add', preferredDirectory: File(ssh!).parent.path);
    final agent = sshAdd == null ? null : await _run(sshAdd, ['-l']);
    return (
      executable: ssh,
      version: versionText,
      agent: switch (agent?.exitCode) {
        0 => SshAgentStatus.available,
        1
            when '${agent?.stdout} ${agent?.stderr}'.contains(
              'The agent has no identities',
            ) =>
          SshAgentStatus.empty,
        _ => SshAgentStatus.unavailable,
      },
      directory: directory,
      hasConfig: hasConfig,
      keyTypes: keys?.exitCode == 0
          ? (keys!.stdout as String)
                .split(RegExp(r'\s+'))
                .where((item) => item.isNotEmpty)
                .toSet()
          : const <String>{},
      usesCustomGitCommand: overriddenCommand,
    );
  }

  Future<List<SshIdentity>> discoverIdentities() async {
    final state = await inspect();
    final ssh = state.executable;
    if (ssh == null || state.version == null) {
      throw const GitFailure('OpenSSH is unavailable. Check Desktop setup.');
    }
    final bin = File(ssh).parent.path;
    final keygen = await _locate('ssh-keygen', preferredDirectory: bin);
    final agent = await _locate('ssh-add', preferredDirectory: bin);
    final identities = <SshIdentity>[];
    if (state.directory case final path? when keygen != null) {
      try {
        await for (final publicFile in Directory(
          path,
        ).list(followLinks: false)) {
          if (publicFile is! File || !publicFile.path.endsWith('.pub')) {
            continue;
          }
          final keyPath = publicFile.path.substring(
            0,
            publicFile.path.length - 4,
          );
          final kind = await FileSystemEntity.type(keyPath, followLinks: false);
          if (kind != FileSystemEntityType.file ||
              !await _isPrivateKey(File(keyPath))) {
            continue;
          }
          final result = await _run(keygen, [
            '-lf',
            publicFile.path,
            '-E',
            'sha256',
          ]);
          if (result?.exitCode != 0) continue;
          final identity = _parseIdentity(
            (result!.stdout as String).trim(),
            keyPath: keyPath,
          );
          if (identity != null) identities.add(identity);
        }
      } on FileSystemException {
        // A user may rely entirely on agent identities or have no ~/.ssh.
      }
    }
    if (agent != null && state.agent == SshAgentStatus.available) {
      final result = await _run(agent, ['-l', '-E', 'sha256']);
      if (result?.exitCode == 0) {
        for (final line in (result!.stdout as String).split('\n')) {
          final identity = _parseIdentity(line.trim());
          if (identity != null) identities.add(identity);
        }
      }
    }
    return identities;
  }

  Future<bool> _isPrivateKey(File file) async {
    RandomAccessFile? reader;
    try {
      reader = await file.open();
      final prefix = String.fromCharCodes(await reader.read(64));
      return RegExp(
        r'^-----BEGIN (?:OPENSSH |RSA |DSA |EC |ENCRYPTED )?PRIVATE KEY-----',
      ).hasMatch(prefix);
    } on FileSystemException {
      return false;
    } finally {
      await reader?.close();
    }
  }

  static SshIdentity? _parseIdentity(String line, {String? keyPath}) {
    final match = RegExp(
      r'^\d+ (SHA256:[A-Za-z0-9+/=]+) (.*?) \(([A-Za-z0-9-]+)\)$',
    ).firstMatch(line);
    if (match == null) return null;
    return SshIdentity(
      fingerprint: match.group(1)!,
      comment: match.group(2)!,
      algorithm: match.group(3)!,
      keyPath: keyPath,
    );
  }

  String? get _sshDirectory {
    final home = _env[Platform.isWindows ? 'USERPROFILE' : 'HOME'];
    if (home == null || !Directory(home).isAbsolute) return null;
    return '$home${Platform.pathSeparator}.ssh';
  }

  Future<bool> _hasCustomGitCommand() async {
    if (_env['GIT_SSH_COMMAND']?.trim().isNotEmpty == true) return true;
    try {
      final result = await git.run(['config', '--get', 'core.sshCommand']);
      return result.exitCode == 0 &&
          (result.stdout as String).trim().isNotEmpty;
    } on GitFailure {
      return false;
    }
  }

  Future<String?> _locate(
    String tool, {
    String? override,
    String? preferredDirectory,
  }) async {
    if (override != null && File(override).isAbsolute) {
      return await File(override).exists() ? override : null;
    }
    final command = override?.isNotEmpty == true
        ? override!
        : Platform.isWindows
        ? '$tool.exe'
        : tool;
    if (command.contains('/') || command.contains('\\')) return null;
    final gitFile = File(git.resolvedExecutable);
    final directories = [
      ?preferredDirectory,
      if (Platform.isWindows && gitFile.isAbsolute)
        '${gitFile.parent.parent.path}/usr/bin',
      ...(_env['PATH'] ?? '').split(Platform.isWindows ? ';' : ':'),
      if (_env['SYSTEMROOT'] case final root? when Platform.isWindows)
        '$root/System32/OpenSSH',
      if (Platform.isMacOS) '/opt/homebrew/bin',
      if (!Platform.isWindows) ...['/usr/local/bin', '/usr/bin', '/bin'],
    ];
    for (final raw in directories) {
      final path = raw.replaceAll('"', '');
      if (!Directory(path).isAbsolute) continue;
      final candidate = File('$path${Platform.pathSeparator}$command');
      if (await candidate.exists()) return candidate.path;
    }
    return null;
  }

  Future<ProcessResult?> _run(String executable, List<String> arguments) async {
    try {
      final process = await Process.start(
        executable,
        arguments,
        workingDirectory: Directory.systemTemp.path,
        environment: {...?environment, 'LC_ALL': 'C'},
      );
      try {
        final result = await Future.wait([
          process.exitCode,
          systemEncoding.decoder.bind(process.stdout).join(),
          systemEncoding.decoder.bind(process.stderr).join(),
        ]).timeout(const Duration(seconds: 3));
        return ProcessResult(
          process.pid,
          result[0] as int,
          result[1],
          result[2],
        );
      } on TimeoutException {
        process.kill();
        return null;
      }
    } on ProcessException {
      return null;
    }
  }
}
