import '../models/checkout.dart';
import '../models/remote_outcome.dart';

abstract interface class SynchronizeOperations {
  Future<List<RemoteOutcome>> fetch(Checkout checkout, {Set<String>? only});
  Future<void> pull(Checkout checkout);
}

typedef ConfirmDirtyPull = Future<bool> Function(Checkout current);

abstract interface class ConfirmedPullOperations {
  Future<void> pullWithConfirmation(
    Checkout checkout,
    ConfirmDirtyPull confirm,
  );
}
