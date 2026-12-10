import '../models/checkout.dart';
import '../models/remote_outcome.dart';

abstract interface class SynchronizeOperations {
  Future<List<RemoteOutcome>> fetch(Checkout checkout, {Set<String>? only});
  Future<void> pull(Checkout checkout);
}
