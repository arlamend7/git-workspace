import '../models/checkout.dart';
import '../models/discovery_result.dart';
import '../models/discovery_scan.dart';

abstract interface class RepositoryDiscovery {
  Future<DiscoveryResult> discover(
    List<String> roots, {
    required bool recursive,
    required List<String> excludes,
  });
}

typedef ValidateCheckout = Future<Checkout> Function(String path);

typedef ScanCheckoutFolders = Future<DiscoveryResults> Function(
  DiscoveryScan scan, {
  required bool Function() cancelled,
  required void Function(DiscoveryProgress progress) onProgress,
});
