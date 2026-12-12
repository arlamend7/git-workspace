import '../../../domains/accounts/contracts/account_repository.dart';
import '../../../domains/repositories/contracts/synchronize_operations.dart';
import '../../../domains/repositories/models/checkout.dart';
import '../../../domains/repositories/models/git_failure.dart';
import '../../../domains/repositories/models/remote_outcome.dart';
import '../../git/git_cli.dart';
import 'local_discovery.dart';

class LocalSynchronize
    implements SynchronizeOperations, ConfirmedPullOperations {
  const LocalSynchronize(
    this.git, {
    this.credentialArguments,
    this.confirmCleanPull,
  });
  final GitCli git;
  final bool Function()? confirmCleanPull;
  final List<String> Function(CredentialRemote remote)? credentialArguments;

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
                ...?credentialArguments?.call((
                  path: current.path,
                  name: remote.name,
                  url: remote.url,
                )),
                'fetch',
                '--',
                remote.name,
              ],
              directory: checkout.path,
              failure: 'Could not fetch from the remote.',
              includeDiagnostics: true,
            );
            outcomes.add(RemoteOutcome(remote.name));
          } on GitFailure catch (error) {
            outcomes.add(
              RemoteOutcome(remote.name, error: error.message, failure: error),
            );
          }
        }
        return outcomes;
      });

  @override
  Future<void> pull(Checkout checkout) => _pull(checkout);

  @override
  Future<void> pullWithConfirmation(
    Checkout checkout,
    ConfirmDirtyPull confirm,
  ) => _pull(checkout, confirm: confirm);

  Future<void> _pull(Checkout checkout, {ConfirmDirtyPull? confirm}) =>
      git.withWorktreeLock(checkout.path, () async {
        final current = await LocalDiscovery(git).inspect(checkout.path);
        if (current == null) {
          throw const GitFailure('The repository is unavailable.');
        }
        if (current.branch == null) {
          throw const GitFailure('Checkout a branch before pulling.');
        }
        final branchConfig = 'branch.${current.branch}';
        final [remote, merge] = await Future.wait([
          for (final key in ['remote', 'merge'])
            git.run([
              'config',
              '--get-all',
              '$branchConfig.$key',
            ], directory: checkout.path),
        ]);
        final remoteName = (remote.stdout as String).trim();
        final upstream = (merge.stdout as String).trim();
        if (remote.exitCode != 0 ||
            merge.exitCode != 0 ||
            remoteName.isEmpty ||
            upstream.isEmpty) {
          throw const GitFailure('The current branch has no upstream.');
        }
        if (remoteName.contains('\n') || upstream.contains('\n')) {
          throw const GitFailure(
            'The current branch must track one upstream branch.',
          );
        }
        if (current.remotes.any(
          (candidate) => candidate.name == remoteName && candidate.url.isEmpty,
        )) {
          throw const GitFailure(
            'Remove embedded credentials from the upstream remote URL before pulling.',
          );
        }
        final remoteUrl = current.remotes
            .where((candidate) => candidate.name == remoteName)
            .firstOrNull
            ?.url;
        if (confirm != null &&
            (current.changedFiles > 0 || confirmCleanPull?.call() == true) &&
            !await confirm(current)) {
          return;
        }
        await git.require(
          [
            if (remoteUrl != null)
              ...?credentialArguments?.call((
                path: current.path,
                name: remoteName,
                url: remoteUrl,
              )),
            'pull',
            '--ff-only',
            '--no-rebase',
            '--no-tags',
            '--',
            remoteName,
            upstream,
          ],
          directory: checkout.path,
          failure: 'Could not fast-forward the current branch.',
          includeDiagnostics: true,
        );
      });
}
