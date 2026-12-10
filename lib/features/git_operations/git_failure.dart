class GitFailure implements Exception {
  const GitFailure(this.message);
  final String message;

  @override
  String toString() => message;
}
