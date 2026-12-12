import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../domains/accounts/contracts/hosted_account_access.dart';

/// Interactive Microsoft sign-in when no desktop Entra client is registered.
/// Do not read the user's active subscription or leave a new CLI session.
final class AzureCli {
  const AzureCli(this.executable);
  final String executable;

  static AzureCli? detect() {
    final env = Platform.environment;
    final directories = [
      if (Platform.isWindows)
        for (final name in ['ProgramFiles', 'ProgramFiles(x86)'])
          if (env[name] case final root?)
            '$root\\Microsoft SDKs\\Azure\\CLI2\\wbin',
      if (Platform.isMacOS) '/opt/homebrew/bin',
      if (!Platform.isWindows) ...['/usr/local/bin', '/usr/bin'],
      ...(env['PATH'] ?? '').split(Platform.isWindows ? ';' : ':'),
    ];
    for (final directory in directories) {
      if (!Directory(directory).isAbsolute) continue;
      for (final name in Platform.isWindows ? ['az.exe', 'az.cmd'] : ['az']) {
        final file = File('$directory${Platform.pathSeparator}$name');
        if (!file.existsSync()) continue;
        if (Platform.isWindows) {
          if (RegExp(r'["%&|<>^!\r\n]').hasMatch(file.path)) continue;
        } else if ((file.statSync().mode & 0x49) == 0) {
          continue;
        }
        return AzureCli(file.path);
      }
    }
    return null;
  }

  static const _resource = '499b84ac-1321-427f-aa17-267ca6975798';
  static const _failed = HostedAccountFailure(
    'Microsoft sign-in did not complete. Retry or use one organization.',
  );

  Future<String> signIn() async {
    final dir = await Directory.systemTemp.createTemp('git-workspace-azure-');
    try {
      await _run(dir, [
        'login',
        '--allow-no-subscriptions',
        '--scope',
        '$_resource/.default',
        '--output',
        'none',
      ]);
      final token = await _run(dir, [
        'account',
        'get-access-token',
        '--resource',
        _resource,
        '--query',
        'accessToken',
        '--output',
        'tsv',
      ]);
      if (token.isEmpty || RegExp(r'\s').hasMatch(token)) throw _failed;
      return token;
    } on ProcessException {
      throw const HostedAccountFailure(
        'Could not start Azure CLI. Check its installation or use one organization.',
      );
    } finally {
      await dir.delete(recursive: true);
    }
  }

  Future<String> _run(Directory dir, List<String> args) async {
    final process = await Process.start(
      executable,
      [...args, '--only-show-errors'],
      runInShell: Platform.isWindows && executable.endsWith('.cmd'),
      workingDirectory: dir.path,
      environment: {
        'AZURE_CONFIG_DIR': dir.path,
        'AZURE_CORE_LOGIN_EXPERIENCE_V2': 'off',
        'AZURE_CORE_ENABLE_BROKER_ON_WINDOWS': 'false',
        'AZURE_CORE_COLLECT_TELEMETRY': 'false',
        'AZURE_LOGGING_ENABLE_LOG_FILE': 'false',
      },
    );
    try {
      // CLI output may include private account details. Never log or display it.
      final results = await Future.wait<Object?>([
        process.exitCode,
        process.stdout.transform(utf8.decoder).join(),
        process.stderr.drain<void>(),
        process.stdin.close(),
      ]).timeout(const Duration(minutes: 3));
      if (results.first != 0) throw _failed;
      return (results[1] as String).trim();
    } on TimeoutException {
      process.kill();
      rethrow;
    }
  }
}
