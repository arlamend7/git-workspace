import 'dart:io';

import '../../domains/repositories/models/git_failure.dart';

/// Builds the `core.sshCommand` value that makes Git use exactly one key.
///
/// Git runs this value through a POSIX shell (Git for Windows includes one), so
/// the path is single-quoted and uses forward slashes. Paths with control
/// characters or a relative location are rejected instead of being passed on.
String sshCommandForKey(String path) {
  if (path.isEmpty ||
      RegExp(r'[\x00-\x1f\x7f]').hasMatch(path) ||
      !File(path).isAbsolute) {
    throw const GitFailure('The saved SSH key path is invalid.');
  }
  final portable = path.replaceAll('\\', '/');
  final quoted = "'${portable.replaceAll("'", "'\\''")}'";
  return 'ssh -i $quoted -o IdentitiesOnly=yes';
}
