import 'git_remote.dart';

enum CheckoutKind { standard, linkedWorktree, submodule, separateGitDirectory }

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
    this.kind = CheckoutKind.standard,
    this.gitDirectory,
    this.gitCommonDirectory,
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
  final CheckoutKind kind;
  final String? gitDirectory;
  final String? gitCommonDirectory;
}
