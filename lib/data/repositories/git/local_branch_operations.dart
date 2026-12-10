import '../../../domains/repositories/contracts/branch_operations.dart';
import '../../../domains/repositories/models/branch_ref.dart';
import '../../../domains/repositories/models/git_failure.dart';
import '../../git/git_cli.dart';

class LocalBranchOperations implements BranchOperations {
  const LocalBranchOperations(this.git);
  final GitCli git;

  @override
  Future<List<BranchRef>> listBranches(String path) async {
    final output = await git.require(
      [
        'for-each-ref',
        '--format=%(refname)%00%(symref)%00%(HEAD)',
        'refs/heads/',
        'refs/remotes/',
      ],
      directory: path,
      failure:
          'Could not list branches. Check that the repository still exists.',
    );
    final result = <BranchRef>[];
    for (final row in output.split('\n')) {
      final fields = row.split('\u0000');
      if (fields.length != 3 || fields[1].isNotEmpty) continue;
      final fullName = fields[0];
      if (fullName.startsWith('refs/heads/')) {
        result.add(
          BranchRef(
            fullName,
            fullName.substring(11),
            null,
            isCurrent: fields[2] == '*',
          ),
        );
      } else if (fullName.startsWith('refs/remotes/')) {
        final short = fullName.substring(13);
        final slash = short.indexOf('/');
        if (slash > 0) {
          result.add(
            BranchRef(
              fullName,
              short.substring(slash + 1),
              short.substring(0, slash),
            ),
          );
        }
      }
    }
    return result;
  }

  @override
  Future<void> checkoutBranch(String path, BranchRef branch) =>
      git.withWorktreeLock(path, () => _checkout(path, branch));

  Future<void> _checkout(String path, BranchRef branch) async {
    final available = await listBranches(path);
    if (!available.any(
      (ref) =>
          ref.fullName == branch.fullName &&
          ref.name == branch.name &&
          ref.remote == branch.remote,
    )) {
      throw const GitFailure(
        'This branch is no longer available. Reload the branch list.',
      );
    }
    if (branch.remote == null) {
      await git.require(
        ['switch', '--no-guess', '--', branch.name],
        directory: path,
        failure: 'Could not switch branches. Check local changes and other worktrees.',
      );
      return;
    }

    final matchingLocal = available.any(
      (ref) => ref.remote == null && ref.name == branch.name,
    );
    if (matchingLocal) {
      final upstream = await git.require(
        ['for-each-ref', '--format=%(upstream)', 'refs/heads/${branch.name}'],
        directory: path,
        failure: 'Could not check the existing local branch.',
      );
      if (upstream.trim() != branch.fullName) {
        throw const GitFailure(
          'A local branch with this name tracks another branch. Create a branch with a different name.',
        );
      }
      await _checkout(
        path,
        BranchRef('refs/heads/${branch.name}', branch.name, null),
      );
      return;
    }
    await git.require(
      [
        'switch',
        '--track',
        '-c',
        branch.name,
        '--',
        '${branch.remote}/${branch.name}',
      ],
      directory: path,
      failure: 'Could not create the local tracking branch. Check local changes and other worktrees.',
    );
  }

  @override
  Future<void> createBranch(
    String path,
    String name,
    String base, {
    required bool checkout,
  }) => git.withWorktreeLock(path, () async {
    if (name.isEmpty || name.contains('\u0000') || name.startsWith('-')) {
      throw const GitFailure('Enter a valid new Git branch name.');
    }
    final normalized = await git.require(
      ['check-ref-format', '--branch', name],
      directory: path,
      failure: 'Enter a valid new Git branch name.',
    );
    if (normalized.trim() != name) {
      throw const GitFailure('Enter a literal Git branch name.');
    }
    if (base != 'HEAD' &&
        !(await listBranches(path)).any((ref) => ref.fullName == base)) {
      throw const GitFailure(
        'The selected base no longer exists. Reload the branch list.',
      );
    }
    await git.require(
      checkout
          ? ['switch', '-c', name, '--', base]
          : ['branch', '--', name, base],
      directory: path,
      failure: 'Could not create the branch. Check for a duplicate name, missing base commit, or conflicting local changes.',
    );
  });
}
