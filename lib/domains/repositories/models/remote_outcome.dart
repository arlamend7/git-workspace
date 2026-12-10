import 'git_failure.dart';

class RemoteOutcome {
  const RemoteOutcome(this.remote, {this.error, this.failure});
  final String remote;
  final String? error;
  final GitFailure? failure;
}
