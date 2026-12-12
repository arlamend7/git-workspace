import 'dart:async';
import 'dart:io';

import '../../domains/accounts/models/ssh_identity.dart';
import '../../domains/repositories/models/git_failure.dart';
import '../git/git_cli.dart';
import 'ssh_executable.dart';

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

  Future<String> _requireKeygen() async {
    final state = await inspect();
    final ssh = state.executable;
    if (ssh == null || state.version == null) {
      throw const GitFailure('OpenSSH is unavailable. Check Desktop setup.');
    }
    final keygen = await _locate(
      'ssh-keygen',
      preferredDirectory: File(ssh).parent.path,
    );
    if (keygen == null) {
      throw const GitFailure('ssh-keygen was not found. Check Desktop setup.');
    }
    return keygen;
  }

  static final _unsafeText = RegExp(r'[\x00-\x1f\x7f]');

  Future<SshIdentity> _identityOf(String keygen, String keyPath) async {
    final result = await _run(keygen, ['-lf', '$keyPath.pub', '-E', 'sha256']);
    final identity = result?.exitCode == 0
        ? _parseIdentity((result!.stdout as String).trim(), keyPath: keyPath)
        : null;
    if (identity == null) throw const GitFailure('Could not read the SSH key.');
    return identity;
  }

  Future<SshIdentity> inspectKey(String path) async {
    if (!File(path).isAbsolute || _unsafeText.hasMatch(path)) {
      throw const GitFailure('Choose a private key file.');
    }
    final file = File(path);
    if (!await file.exists() || !await _isPrivateKey(file)) {
      throw const GitFailure('That file is not an SSH private key.');
    }
    if (!await File('$path.pub').exists()) {
      throw const GitFailure(
        'The matching public key (.pub) was not found next to the private key.',
      );
    }
    return _identityOf(await _requireKeygen(), path);
  }

  Future<SshIdentity> generateKey({
    required String fileName,
    required String comment,
    bool rsa = false,
  }) async {
    if (!RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$').hasMatch(fileName)) {
      throw const GitFailure(
        'Use letters, numbers, dots, dashes or underscores for the key file name.',
      );
    }
    if (comment.length > 100 || _unsafeText.hasMatch(comment)) {
      throw const GitFailure(
        'The key comment is too long or has invalid characters.',
      );
    }
    final directory = _sshDirectory;
    if (directory == null) {
      throw const GitFailure('Could not locate your SSH folder.');
    }
    final keygen = await _requireKeygen();
    final target = '$directory${Platform.pathSeparator}$fileName';
    for (final path in [target, '$target.pub']) {
      if (await FileSystemEntity.type(path, followLinks: false) !=
          FileSystemEntityType.notFound) {
        throw GitFailure(
          'A key named $fileName already exists. Choose another name.',
        );
      }
    }
    if (!await Directory(directory).exists()) {
      await Directory(directory).create(recursive: true);
      if (!Platform.isWindows) await _run('chmod', ['700', directory]);
    }
    final result = await _run(keygen, [
      '-t',
      if (rsa) ...['rsa', '-b', '4096'] else 'ed25519',
      '-f',
      target,
      '-N',
      '',
      '-C',
      comment,
      '-q',
    ]);
    if (result?.exitCode != 0) {
      throw const GitFailure('Could not generate the SSH key.');
    }
    return _identityOf(keygen, target);
  }

  Future<String> readPublicKey(String keyPath) async {
    if (!File(keyPath).isAbsolute || _unsafeText.hasMatch(keyPath)) {
      throw const GitFailure('Choose a private key file.');
    }
    try {
      final text = (await File('$keyPath.pub').readAsString()).trim();
      if (text.length > 4000 ||
          text.contains('\n') ||
          !RegExp(r'^(ssh|ecdsa|sk)-').hasMatch(text)) {
        throw const GitFailure('The public key file is not valid.');
      }
      return text;
    } on FileSystemException {
      throw const GitFailure('The public key file could not be read.');
    }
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
  }) => locateSshTool(
    tool,
    git.resolvedExecutable,
    _env,
    override: override,
    preferredDirectory: preferredDirectory,
  );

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
