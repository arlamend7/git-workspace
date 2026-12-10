import 'git_remote.dart';

class Checkout {
  const Checkout({
    required this.path,
    required this.name,
    required this.branch,
    required this.changedFiles,
    this.ahead,
    this.behind,
    this.upstream,
    this.upstreamRemote,
    this.remotes = const [],
  });

  final String path;
  final String name;
  final String? branch;
  final int changedFiles;
  final int? ahead;
  final int? behind;
  final String? upstream;
  final String? upstreamRemote;
  final List<GitRemote> remotes;
}
