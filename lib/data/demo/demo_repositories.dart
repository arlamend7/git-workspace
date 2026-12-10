import '../../domains/repositories/contracts/branch_operations.dart';
import '../../domains/repositories/contracts/repository_discovery.dart';
import '../../domains/repositories/contracts/synchronize_operations.dart';
import '../../domains/repositories/models/branch_ref.dart';
import '../../domains/repositories/models/checkout.dart';
import '../../domains/repositories/models/clone_request.dart';
import '../../domains/repositories/models/discovery_result.dart';
import '../../domains/repositories/models/git_failure.dart';
import '../../domains/repositories/models/git_remote.dart';
import '../../domains/repositories/models/remote_outcome.dart';

/// The browser preview operates on in-memory records and never runs Git.
class DemoRepositories
    implements RepositoryDiscovery, BranchOperations, SynchronizeOperations {
  DemoRepositories() {
    _add(
      '/demo/workspace-api',
      'https://example.invalid/workspace-api.git',
      behind: 2,
    );
    _add('/demo/workspace-web', 'https://example.invalid/workspace-web.git');
  }

  final _checkouts = <String, Checkout>{};
  final _branches = <String, Set<String>>{};

  Checkout _add(String path, String url, {int behind = 0}) {
    final name = path.split('/').last;
    _branches[path] = {'main', 'develop'};
    return _checkouts[path] = Checkout(
      path: path,
      name: name,
      branch: 'main',
      changedFiles: 0,
      behind: behind,
      ahead: 0,
      upstream: 'origin/main',
      upstreamRemote: 'origin',
      remotes: [GitRemote('origin', url)],
    );
  }

  Checkout _find(String path) {
    final checkout = _checkouts[path];
    if (checkout == null) throw const GitFailure('Demo checkout unavailable.');
    return checkout;
  }

  void _update(Checkout old, String branch, int behind) {
    _checkouts[old.path] = Checkout(
      path: old.path,
      name: old.name,
      branch: branch,
      changedFiles: old.changedFiles,
      behind: behind,
      ahead: 0,
      upstream: 'origin/$branch',
      upstreamRemote: 'origin',
      remotes: old.remotes,
    );
  }

  @override
  Future<DiscoveryResult> discover(
    List<String> roots, {
    required bool recursive,
    required List<String> excludes,
  }) async => DiscoveryResult(_checkouts.values.toList());

  Future<Checkout> clone(CloneRequest request) async {
    final name = CloneRequest.checkoutName(request.url);
    if (name == null) throw const GitFailure('Enter a valid repository URL.');
    final path =
        '${request.destination.replaceFirst(RegExp(r'/+$'), '')}/$name';
    if (_checkouts.containsKey(path)) {
      throw const GitFailure('This demo folder already exists.');
    }
    return _add(path, request.url);
  }

  @override
  Future<List<BranchRef>> listBranches(String path) async {
    final current = _find(path).branch;
    return [
      for (final branch in _branches[path]!)
        BranchRef(
          'refs/heads/$branch',
          branch,
          null,
          isCurrent: branch == current,
        ),
      const BranchRef('refs/remotes/origin/main', 'main', 'origin'),
    ];
  }

  @override
  Future<void> checkoutBranch(String path, BranchRef branch) async {
    final checkout = _find(path);
    _branches[path]!.add(branch.name);
    _update(
      checkout,
      branch.name,
      branch.name == checkout.branch ? checkout.behind ?? 0 : 0,
    );
  }

  @override
  Future<void> createBranch(
    String path,
    String name,
    String base, {
    required bool checkout,
  }) async {
    final current = _find(path);
    if (!_branches[path]!.add(name)) {
      throw const GitFailure('This branch already exists.');
    }
    if (checkout) _update(current, name, 0);
  }

  @override
  Future<List<RemoteOutcome>> fetch(
    Checkout checkout, {
    Set<String>? only,
  }) async => [
    for (final remote in _find(checkout.path).remotes)
      if (only == null || only.contains(remote.name))
        RemoteOutcome(remote.name),
  ];

  @override
  Future<void> pull(Checkout checkout) async {
    final current = _find(checkout.path);
    _update(current, current.branch ?? 'main', 0);
  }
}
