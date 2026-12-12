import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../domains/repositories/models/git_failure.dart';
import '../ssh/ssh_executable.dart';
import '../storage/file_workspace_storage.dart';

class GitCli {
  const GitCli({this.executable = 'git', this.resolveExecutable});
  final String executable;
  final String Function()? resolveExecutable;

  static Directory get managedCredentialManagerDirectory => Directory(
    '${FileWorkspaceStorage.forDesktop().file.parent.path}/credential-manager',
  );

  static String get _path {
    final env = Platform.environment;
    final path = env['PATH'] ?? '';
    if (Platform.isMacOS) {
      // Finder-launched apps may start without Homebrew on PATH.
      return '$path:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin';
    }
    if (env['HOME'] case final home? when Platform.isLinux) {
      return '$path:$home/.dotnet/tools:${managedCredentialManagerDirectory.path}';
    }
    return path;
  }

  String get _binary {
    final configured = resolveExecutable?.call() ?? executable;
    if (configured != 'git') return configured;
    if (Platform.isMacOS) {
      for (final path in ['/opt/homebrew/bin/git', '/usr/local/bin/git']) {
        if (File(path).existsSync()) return path;
      }
    }
    if (!Platform.isWindows) {
      for (final folder in _path.split(':')) {
        final candidate = File('$folder/git');
        if (folder.isNotEmpty &&
            candidate.isAbsolute &&
            (candidate.statSync().mode & 0x49) != 0 &&
            candidate.existsSync()) {
          return candidate.path;
        }
      }
      return configured;
    }

    // A running Windows app retains its original PATH after installation.
    final env = Platform.environment;
    for (final folder in [
      ..._path.split(';').where((folder) => folder.isNotEmpty),
      if (env['ProgramFiles'] case final root?) '$root/Git/cmd',
      if (env['ProgramFiles(x86)'] case final root?) '$root/Git/cmd',
      if (env['LOCALAPPDATA'] case final root?) '$root/Programs/Git/cmd',
    ]) {
      final candidate = File('${folder.replaceAll('"', '')}/git.exe');
      if (candidate.isAbsolute && candidate.existsSync()) return candidate.path;
    }
    return configured;
  }

  String get resolvedExecutable => _binary;

  Future<String?> installedVersion() async {
    try {
      final result = await _runCredentialCommand(['--version']);
      final output = (result.stdout as String).trim();
      return result.exitCode == 0 &&
              RegExp(r'^git version [0-9]').hasMatch(output)
          ? output
          : null;
    } on ProcessException {
      return null;
    } on TimeoutException {
      return null;
    }
  }

  Future<List<({String scope, String origin, String value})>> inspectConfig(
    String key, {
    String? directory,
  }) async {
    final result = await _runCredentialCommand([
      'config',
      '--includes',
      '--null',
      '--show-scope',
      '--show-origin',
      '--get-all',
      key,
    ], directory: directory);
    if (result.exitCode == 1) return const [];
    if (result.exitCode != 0) {
      throw const GitFailure('Could not inspect the active Git configuration.');
    }
    final fields = (result.stdout as String).split('\u0000');
    if (fields.length % 3 != 1 || fields.last.isNotEmpty) {
      throw const GitFailure(
        'Git returned an unexpected configuration format.',
      );
    }
    return [
      for (var index = 0; index + 2 < fields.length; index += 3)
        (
          scope: fields[index],
          origin: fields[index + 1],
          value: fields[index + 2],
        ),
    ];
  }

  Future<String?> credentialManagerVersion() async {
    try {
      final result = await _runCredentialCommand([
        'credential-manager',
        '--version',
      ]);
      final output = (result.stdout as String).trim();
      return result.exitCode == 0 && output.isNotEmpty ? output : null;
    } on ProcessException {
      return null;
    } on TimeoutException {
      return null;
    }
  }

  Future<String?> credentialStore() async {
    final override = Platform.environment['GCM_CREDENTIAL_STORE'];
    if (override != null && override.isNotEmpty) return override;
    try {
      final result = await _runCredentialCommand([
        'config',
        '--get-urlmatch',
        'credential.credentialStore',
        'https://github.com',
      ]);
      final output = (result.stdout as String).trim();
      return result.exitCode == 0 && output.isNotEmpty ? output : null;
    } on ProcessException {
      return null;
    } on TimeoutException {
      return null;
    }
  }

  Future<void> configureLinuxCredentialStore() async {
    if (await credentialStore() != null) return;
    await require([
      'config',
      '--global',
      'credential.https://github.com.credentialStore',
      'secretservice',
    ], failure: 'Could not configure the Linux credential store for GitHub.');
  }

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
    final protectedAccount = _protectedAccountFor(args);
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
          if (!Platform.isWindows) 'PATH': _path,
          'GIT_TERMINAL_PROMPT': '0',
          'GIT_TRACE': '0',
          'GIT_TRACE_PACKET': '0',
          'GIT_TRACE_CURL': '0',
          'GIT_CURL_VERBOSE': '0',
          ..._credentialEnvironment(protectedAccount),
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

  Future<ProcessResult> managedCredential({
    required String action,
    required String input,
    required String id,
    String provider = 'generic',
    bool interactive = false,
  }) => _runCredentialCommand(
    [
      ...protectedCredentialOptions(id),
      '-c',
      'credential.provider=$provider',
      '-c',
      'credential.useHttpPath=${provider == "azure-repos"}',
      '-c',
      'credential.azreposCredentialType=oauth',
      '-c',
      'credential.gitLabAuthModes=browser',
      '-c',
      'credential.bitbucketAuthModes=oauth',
      'credential-manager',
      action,
    ],
    input: input,
    browser: interactive,
    protectedAccount: id,
  );

  Future<ProcessResult> testSshHost(String host, String? path) async {
    final ssh = await locateSshTool(
      'ssh',
      resolvedExecutable,
      Platform.environment,
      override: Platform.environment['GIT_SSH'],
    );
    if (ssh == null) throw const GitFailure('OpenSSH was not found.');
    final process = await Process.start(
      ssh,
      [
        '-T',
        '-o',
        'BatchMode=yes',
        '-o',
        'StrictHostKeyChecking=yes',
        '-o',
        'ConnectTimeout=10',
        if (path != null) ...['-i', path, '-o', 'IdentitiesOnly=yes'],
        'git@$host',
      ],
      environment: {if (!Platform.isWindows) 'PATH': _path},
    );
    try {
      final stdout = process.stdout.transform(utf8.decoder).join();
      final stderr = process.stderr.transform(utf8.decoder).join();
      await process.stdin.close();
      final code = await process.exitCode.timeout(const Duration(seconds: 15));
      return ProcessResult(process.pid, code, await stdout, await stderr);
    } finally {
      process.kill();
    }
  }

  Future<ProcessResult> _githubLogin(
    String username, {
    Uri? server,
    String? namespace,
  }) => _runCredentialCommand(
    [
      if (namespace != null) ...protectedCredentialOptions(namespace),
      'credential-manager',
      'github',
      'login',
      if (server != null && server.authority != 'github.com') ...[
        '--url',
        server.origin,
      ],
      if (username.isNotEmpty) ...['--username', username],
      '--browser',
      '--force',
    ],
    browser: true,
    protectedAccount: namespace,
  );

  Future<bool> signInWithGitHub(String username) async =>
      (await _githubLogin(username)).exitCode == 0;

  // Login must open the browser even if the system has a cached GitHub
  // account. Only read the result from this attempt's isolated namespace.
  Future<ProcessResult> githubBrowserCredential(
    Uri server,
    String username,
    String id,
  ) async {
    final namespace = 'login-$id-${DateTime.now().microsecondsSinceEpoch}';
    final login = await _githubLogin(
      username,
      server: server,
      namespace: namespace,
    );
    if (login.exitCode != 0) {
      return ProcessResult(login.pid, login.exitCode, '', '');
    }
    final input = 'protocol=https\nhost=${server.authority}\n\n';
    Future<ProcessResult> credential(String action) => managedCredential(
      action: action,
      input: input,
      id: namespace,
      provider: 'github',
    );
    try {
      return await credential('get');
    } finally {
      await credential('erase');
    }
  }

  Future<ProcessResult> checkRemote(
    String url, {
    required List<String> credentialArguments,
    bool interactive = false,
  }) => _runCredentialCommand(
    [
      '-c',
      'protocol.allow=never',
      '-c',
      'protocol.https.allow=always',
      '-c',
      'protocol.ssh.allow=always',
      ...credentialArguments,
      if (interactive) ...[
        '-c',
        'credential.helper=',
        '-c',
        'credential.helper=manager',
      ],
      'ls-remote',
      '--',
      url,
      'HEAD',
    ],
    browser: interactive,
    captureStderr: true,
    timeout: interactive
        ? const Duration(minutes: 3)
        : const Duration(seconds: 30),
  );

  static List<String> protectedCredentialOptions(String accountId) {
    if (!RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(accountId)) {
      throw const GitFailure('Invalid Git Workspace account identifier.');
    }
    return [
      '-c',
      'credential.credentialStore=$_protectedStore',
      '-c',
      'credential.namespace=git-workspace-$accountId',
    ];
  }

  static String get _protectedStore => Platform.isMacOS
      ? 'keychain'
      : Platform.isWindows
      ? 'wincredman'
      : 'secretservice';

  static final _protectedNamespace = RegExp(
    r'^credential\.namespace=git-workspace-([a-zA-Z0-9_-]+)$',
  );

  static String? _protectedAccountFor(List<String> args) {
    for (
      var index = 0;
      index < args.length && args[index] == '-c';
      index += 2
    ) {
      if (index + 1 >= args.length) break;
      final account = _protectedNamespace.firstMatch(args[index + 1])?.group(1);
      if (account != null) return account;
    }
    return null;
  }

  static Map<String, String> _credentialEnvironment(String? accountId) => {
    'GCM_TRACE': '0',
    'GCM_TRACE_SECRETS': '0',
    if (accountId != null) ...{
      'GCM_NAMESPACE': 'git-workspace-$accountId',
      'GCM_CREDENTIAL_STORE': _protectedStore,
    },
  };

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
    Duration? timeout,
    bool captureStderr = false,
    String? directory,
  }) async {
    final process = await Process.start(
      _binary,
      args,
      workingDirectory: directory ?? Directory.systemTemp.path,
      environment: {
        if (!Platform.isWindows) 'PATH': _path,
        'GIT_TERMINAL_PROMPT': '0',
        'GIT_ASKPASS': '',
        'SSH_ASKPASS': '',
        'GCM_INTERACTIVE': browser ? 'true' : 'false',
        ..._credentialEnvironment(
          protectedAccount ?? _protectedAccountFor(args),
        ),
        if (browser) 'GCM_GITHUB_AUTHMODES': 'browser',
      },
    );
    final stdout = const Utf8Codec(allowMalformed: true).decoder
        .bind(process.stdout)
        .join();
    final stderr = captureStderr
        ? const Utf8Codec(allowMalformed: true).decoder
              .bind(process.stderr)
              .join()
        : process.stderr.drain<void>().then((_) => '');
    try {
      if (input != null) process.stdin.write(input);
      await process.stdin.close();
      final code = await process.exitCode.timeout(
        timeout ??
            (browser
                ? const Duration(minutes: 3)
                : const Duration(seconds: 10)),
      );
      return ProcessResult(process.pid, code, await stdout, await stderr);
    } finally {
      process.kill();
    }
  }

  Future<String> require(
    List<String> args, {
    String? directory,
    required String failure,
    bool includeDiagnostics = false,
  }) async {
    final result = await run(args, directory: directory);
    if (result.exitCode != 0) {
      if (!includeDiagnostics) throw GitFailure(failure);
      // Omit per-command Git configuration, including credential helper options.
      var firstArgument = 0;
      while (firstArgument + 1 < args.length && args[firstArgument] == '-c') {
        firstArgument += 2;
      }
      final output = [
        (result.stdout as String).trim(),
        (result.stderr as String).trim(),
      ].where((line) => line.isNotEmpty).join('\n');
      throw GitFailure(
        failure,
        command: _redactSecrets('git ${args.skip(firstArgument).join(' ')}'),
        output: _redactSecrets(output),
        exitCode: result.exitCode,
      );
    }
    return result.stdout as String;
  }

  static String _redactSecrets(String text) => text
      .replaceAllMapped(
        RegExp(r'(https?://)[^\s/]+@', caseSensitive: false),
        (match) => '${match[1]}[redacted]@',
      )
      .replaceAllMapped(
        RegExp(r'(https?://[^\s?]+)\?[^\s]+', caseSensitive: false),
        (match) => '${match[1]}?[redacted]',
      )
      .replaceAllMapped(
        RegExp(
          r'((?:proxy-)?authorization|cookie|set-cookie)(?::|=)[^\r\n]*',
          caseSensitive: false,
        ),
        (match) => '${match[1]}: [redacted]',
      );
}
