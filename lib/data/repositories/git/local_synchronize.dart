import '../../../domains/repositories/contracts/synchronize_operations.dart';
import '../../../domains/repositories/models/checkout.dart';
import '../../../domains/repositories/models/git_failure.dart';
import '../../../domains/repositories/models/remote_outcome.dart';
import '../../git/git_cli.dart';
import 'local_discovery.dart';

class LocalSynchronize implements SynchronizeOperations {
  const LocalSynchronize(this.git, {this.credentialArguments});
  final GitCli git;
  final List<String> Function(String url)? credentialArguments;

  @override
  Future<List<RemoteOutcome>> fetch(Checkout checkout, {Set<String>? only}) =>
      git.withWorktreeLock(checkout.path, () async {
        final current = await LocalDiscovery(git).inspect(checkout.path);
        if (current == null) {
          throw const GitFailure('The repository is unavailable.');
        }
        final outcomes = <RemoteOutcome>[];
        for (final remote in current.remotes) {
          if (only != null && !only.contains(remote.name)) continue;
          if (remote.url.isEmpty) {
            outcomes.add(
              RemoteOutcome(
                remote.name,
                error:
                    'Remove credentials from the remote URL before fetching.',
              ),
            );
            continue;
          }
          try {
            await git.require(
              [
                ...?credentialArguments?.call(remote.url),
                'fetch',
                '--',
                remote.name,
              ],
              directory: checkout.path,
              failure: 'Fetch failed. Verify network access, the remote URL, and Git credentials.',
            );
            outcomes.add(RemoteOutcome(remote.name));
          } on GitFailure catch (error) {
            outcomes.add(RemoteOutcome(remote.name, error: error.message));
          }
        }
        return outcomes;
      });

  @override
  Future<void> pull(Checkout checkout) =>
      git.withWorktreeLock(checkout.path, () async {
        final current = await LocalDiscovery(git).inspect(checkout.path);
        if (current == null) {
          throw const GitFailure('The repository is unavailable.');
        }
        if (current.branch == null) {
          throw const GitFailure('Checkout a branch before pulling.');
        }
        if (current.ahead == null || current.behind == null) {
          throw const GitFailure('The current branch has no upstream.');
        }
        final remote = await git.require(
          ['config', '--get', 'branch.${current.branch}.remote'],
          directory: checkout.path,
          failure: 'Could not read the upstream remote.',
        );
        if (current.remotes.any(
          (candidate) =>
              candidate.name == remote.trim() && candidate.url.isEmpty,
        )) {
          throw const GitFailure(
            'Remove embedded credentials from the upstream remote URL before pulling.',
          );
        }
        final remoteUrl = current.remotes
            .where((candidate) => candidate.name == remote.trim())
            .firstOrNull
            ?.url;
        await git.require(
          [
            if (remoteUrl != null) ...?credentialArguments?.call(remoteUrl),
            'pull',
            '--ff-only',
            '--no-rebase',
          ],
          directory: checkout.path,
          failure: 'Fast-forward pull failed. Check for divergence, local changes, or an offline upstream.',
        );
      });
}
