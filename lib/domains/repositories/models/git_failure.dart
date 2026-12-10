class GitFailure implements Exception {
  const GitFailure(this.message, {this.command, this.output, this.exitCode});
  final String message;
  final String? command;
  final String? output;
  final int? exitCode;

  @override
  String toString() => message;
}
