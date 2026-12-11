import 'checkout.dart';

const commonDiscoveryExclusions = [
  '.dart_tool',
  '.gradle',
  '.venv',
  '__pycache__',
  'build',
  'dist',
  'node_modules',
  'obj',
  'DerivedData',
];

class DiscoveryScan {
  const DiscoveryScan({
    required this.folders,
    required this.exclusions,
    required this.deep,
    required this.includeSubmodules,
  });

  final List<String> folders;
  final List<String> exclusions;
  final bool deep;
  final bool includeSubmodules;
}

typedef DiscoveryProgress = ({
  String? currentPath,
  int directories,
  int found,
  int excluded,
  Map<String, int> folderCounts,
});

typedef DiscoveryResults = ({List<Checkout> checkouts, int skipped});
