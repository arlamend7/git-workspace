import '../../domains/repositories/models/checkout.dart';

class RemoteOutcome {
  const RemoteOutcome(this.remote, {this.error});
  final String remote;
  final String? error;
}

abstract interface class SynchronizeOperations {
  Future<List<RemoteOutcome>> fetch(Checkout checkout, {Set<String>? only});
  Future<void> pull(Checkout checkout);
}
