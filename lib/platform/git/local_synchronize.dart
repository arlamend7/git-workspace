import '../../features/git_operations/synchronize.dart';
import '../../features/repositories/repositories.dart';
import 'git_cli.dart';
import 'local_discovery.dart';

class LocalSynchronize implements SynchronizeOperations {
  const LocalSynchronize(this.git);
  final GitCli git;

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
              ['fetch', '--', remote.name],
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
}
