import 'checkout.dart';

class DiscoveryResult {
  const DiscoveryResult(this.checkouts, {this.warnings = const []});
  final List<Checkout> checkouts;
  final List<String> warnings;
}
