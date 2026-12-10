import 'dart:convert';
import 'dart:io';

import '../../domains/accounts/models/git_identity.dart';
import '../../domains/repositories/models/git_failure.dart';

class GitCli {
  const GitCli({this.executable = 'git', this.resolveExecutable});
  final String executable;
  final String Function()? resolveExecutable;

  // Finder-launched apps may start without Homebrew on PATH.
  static String get _macPath =>
      '${Platform.environment['PATH'] ?? '/usr/bin:/bin'}:/opt/homebrew/bin:/usr/local/bin';

  String get _binary => resolveExecutable?.call() ?? executable;

  static Future<String> checkExecutable(String path) async {
    if (path.isNotEmpty &&
        (!File(path).isAbsolute || !await File(path).exists())) {
      throw const GitFailure(
        'Enter the absolute path to an existing Git executable.',
      );
    }
    final output = await GitCli(executable: path.isEmpty ? 'git' : path)
        .require(
          ['--version'],
          failure: 'Could not read a version from the selected Git executable.',
        );
    final version = output.trim();
    if (!RegExp(r'^git version [0-9]').hasMatch(version)) {
      throw const GitFailure(
        'The selected executable did not report a Git version.',
      );
    }
    return version;
  }

  static final _queues = <String, Future<void>>{};

  Future<GitIdentity?> readGlobalIdentity() async {
    try {
      final values = await Future.wait([
        _readGlobalConfig('user.name'),
        _readGlobalConfig('user.email'),
      ]);
      final [name, email] = values;
      return name == null && email == null ? null : (name: name, email: email);
    } on GitFailure {
      return null;
    }
  }

  Future<String?> _readGlobalConfig(String key) async {
    final result = await run([
      'config',
      '--global',
      '--includes',
      '--get',
      key,
    ]);
    final value = (result.stdout as String).trim();
    return result.exitCode == 0 && value.isNotEmpty ? value : null;
  }

  Future<T> withWorktreeLock<T>(
    String path,
    Future<T> Function() runJob,
  ) async {
    final raw = await require(
      ['rev-parse', '--path-format=absolute', '--git-common-dir'],
      directory: path,
      failure: 'The Git worktree is unavailable.',
    );
    final resolved = await Directory(raw.trimRight()).resolveSymbolicLinks();
    final key = Platform.isWindows ? resolved.toLowerCase() : resolved;
    final previous = _queues[key] ?? Future.value();
    final job = previous.then((_) => runJob());
    final end = job.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    _queues[key] = end;
    try {
      return await job;
    } finally {
      if (identical(_queues[key], end)) _queues.remove(key);
    }
  }

  Future<ProcessResult> run(List<String> args, {String? directory}) async {
    try {
      return await Process.run(
        _binary,
        [
          '-c',
          'core.quotepath=false',
          '-c',
          'protocol.ext.allow=never',
          ...args,
        ],
        workingDirectory: directory,
        environment: {
          if (Platform.isMacOS) 'PATH': _macPath,
          'GIT_TERMINAL_PROMPT': '0',
          'GCM_INTERACTIVE': 'Never',
          'LC_ALL': 'C',
        },
        stdoutEncoding: const Utf8Codec(allowMalformed: true),
        stderrEncoding: const Utf8Codec(allowMalformed: true),
      );
    } on ProcessException {
      throw const GitFailure(
        'Git could not be started. Check the Git executable in Settings.',
      );
    }
  }

  Future<bool> signInWithGitHub(String username) async {
    final result = await _runCredentialCommand([
      'credential-manager',
      'github',
      'login',
      '--username',
      username,
      '--browser',
      '--force',
    ], browser: true);
    return result.exitCode == 0;
  }

  static List<String> protectedCredentialOptions(String accountId) {
    if (!RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(accountId)) {
      throw const GitFailure('Invalid Git Workspace account identifier.');
    }
    final store = Platform.isMacOS
        ? 'keychain'
        : Platform.isWindows
        ? 'wincredman'
        : 'secretservice';
    return [
      '-c',
      'credential.credentialStore=$store',
      '-c',
      'credential.namespace=git-workspace-$accountId',
    ];
  }

  Future<ProcessResult> writeProtectedCredential(
    String input,
    String accountId, {
    bool erase = false,
  }) => _runCredentialCommand(
    [
      ...protectedCredentialOptions(accountId),
      'credential-manager',
      erase ? 'erase' : 'store',
    ],
    input: input,
    protectedAccount: accountId,
  );

  Future<ProcessResult> readCredential(
    String input, {
    bool managerOnly = false,
    String? protectedAccount,
  }) => _runCredentialCommand(
    [
      '-c',
      'core.askPass=',
      '-c',
      'credential.interactive=false',
      if (managerOnly) ...[
        '-c',
        'credential.helper=',
        '-c',
        'credential.helper=manager',
      ],
      if (protectedAccount != null)
        ...protectedCredentialOptions(protectedAccount),
      'credential',
      'fill',
    ],
    input: input,
    protectedAccount: protectedAccount,
  );

  Future<ProcessResult> _runCredentialCommand(
    List<String> args, {
    String? input,
    bool browser = false,
    String? protectedAccount,
  }) async {
    final process = await Process.start(
      _binary,
      args,
      workingDirectory: Directory.systemTemp.path,
      environment: {
        if (Platform.isMacOS) 'PATH': _macPath,
        'GIT_TERMINAL_PROMPT': '0',
        'GIT_ASKPASS': '',
        'SSH_ASKPASS': '',
        'GCM_INTERACTIVE': browser ? 'true' : 'false',
        if (browser) 'GCM_GITHUB_AUTHMODES': 'browser',
        if (protectedAccount != null) ...{
          'GCM_NAMESPACE': 'git-workspace-$protectedAccount',
          'GCM_TRACE_SECRETS': 'false',
          'GCM_CREDENTIAL_STORE': Platform.isMacOS
              ? 'keychain'
              : Platform.isWindows
              ? 'wincredman'
              : 'secretservice',
        },
      },
    );
    final stdout = const Utf8Codec(allowMalformed: true).decoder
        .bind(process.stdout)
        .join();
    final stderr = process.stderr.drain<void>();
    try {
      if (input != null) process.stdin.write(input);
      await process.stdin.close();
      final code = await process.exitCode.timeout(
        browser ? const Duration(minutes: 3) : const Duration(seconds: 10),
      );
      await stderr;
      return ProcessResult(process.pid, code, await stdout, '');
    } finally {
      process.kill();
    }
  }

  Future<String> require(
    List<String> args, {
    String? directory,
    required String failure,
  }) async {
    final result = await run(args, directory: directory);
    if (result.exitCode != 0) throw GitFailure(failure);
    return result.stdout as String;
  }
}
