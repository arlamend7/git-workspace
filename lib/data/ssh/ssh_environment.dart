import 'dart:async';
import 'dart:io';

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
