import '../models/checkout.dart';
import '../models/discovery_result.dart';

abstract interface class RepositoryDiscovery {
  Future<DiscoveryResult> discover(
    List<String> roots, {
    required bool recursive,
    required List<String> excludes,
  });
}

typedef ValidateCheckout = Future<Checkout> Function(String path);
