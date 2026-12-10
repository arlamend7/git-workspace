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

typedef ScanCheckoutFolders =
    Future<({List<String> folders, int skipped})> Function({
      required List<String> monitoredFolders,
      required List<String> excludes,
      required bool Function() cancelled,
      required void Function(int checked) onProgress,
    });
