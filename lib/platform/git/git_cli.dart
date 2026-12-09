import 'dart:convert';
import 'dart:io';

class GitFailure implements Exception {
  const GitFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

class GitCli {
  const GitCli({this.executable = 'git'});
  final String executable;

  Future<ProcessResult> run(List<String> args, {String? directory}) async {
    try {
      return await Process.run(
        executable,
        [
          '-c',
          'core.quotepath=false',
          '-c',
          'protocol.ext.allow=never',
          ...args,
        ],
        workingDirectory: directory,
        environment: {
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
