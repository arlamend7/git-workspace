import '../../domains/repositories/models/checkout.dart';

class CloneRequest {
  const CloneRequest({
    required this.url,
    required this.destination,
    this.accountId,
  });
  final String url;
  final String destination;
  final String? accountId;

  static String? remoteHost(String url) {
    final parsed = Uri.tryParse(url);
    if (parsed != null && parsed.hasAuthority) {
      if (parsed.host.isEmpty ||
          parsed.pathSegments.isEmpty ||
          parsed.hasQuery ||
          parsed.hasFragment) {
        return null;
      }
      if (parsed.scheme == 'https' && parsed.userInfo.isEmpty) {
        return parsed.host.toLowerCase();
      }
      if (parsed.scheme == 'ssh' && !parsed.userInfo.contains(':')) {
        return parsed.host.toLowerCase();
      }
      return null;
    }
    return RegExp(r'^[a-zA-Z0-9_-]+@([a-zA-Z0-9.-]+):[^\s]+$')
        .firstMatch(url)
        ?.group(1)
        ?.toLowerCase();
  }

  static String? checkoutName(String url) {
    if (remoteHost(url) == null) return null;
    final name = url
        .split(RegExp('[/\\:]'))
        .last
        .replaceFirst(RegExp(r'\.git$'), '');
    if (!RegExp(r'^[a-zA-Z0-9_-][a-zA-Z0-9._-]*$').hasMatch(name) ||
        name.endsWith('.') ||
        RegExp(
          r'^(?:con|prn|aux|nul|com[0-9]|lpt[0-9])(?:\.|$)',
          caseSensitive: false,
        ).hasMatch(name)) {
      return null;
    }
    return name;
  }
}

typedef CloneRepository = Future<Checkout> Function(CloneRequest request);
