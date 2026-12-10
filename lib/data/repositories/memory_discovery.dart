import '../../domains/repositories/contracts/repository_discovery.dart';
import '../../domains/repositories/models/checkout.dart';
import '../../domains/repositories/models/discovery_result.dart';

class MemoryDiscovery implements RepositoryDiscovery {
  const MemoryDiscovery([this.examples = const []]);
  final List<Checkout> examples;

  @override
  Future<DiscoveryResult> discover(
    List<String> roots, {
    required bool recursive,
    required List<String> excludes,
  }) async => DiscoveryResult(examples);
}
