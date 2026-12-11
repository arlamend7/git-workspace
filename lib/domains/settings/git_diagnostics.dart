typedef GitDiagnostic = ({String label, String value, String? origin});

abstract interface class GitDiagnostics {
  Future<List<GitDiagnostic>> inspectGit({String? directory});
}
