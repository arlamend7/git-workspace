import '../../features/git_operations/branches.dart';
import 'git_cli.dart';

class LocalBranchOperations implements BranchOperations {
  const LocalBranchOperations(this.git);
  final GitCli git;

  @override
  Future<List<BranchRef>> listBranches(String path) async {
    final output = await git.require(
      [
        'for-each-ref',
        '--format=%(refname)%00%(symref)',
        'refs/heads/',
        'refs/remotes/',
      ],
      directory: path,
      failure:
          'Could not list branches. Check that the repository still exists.',
    );
    final result = <BranchRef>[];
    for (final row in output.trimRight().split('\n')) {
      final fields = row.split('\u0000');
      if (fields.length != 2 || fields[1].isNotEmpty) continue;
      final fullName = fields[0];
      if (fullName.startsWith('refs/heads/')) {
        result.add(BranchRef(fullName, fullName.substring(11), null));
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
}
