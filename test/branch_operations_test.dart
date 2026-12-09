import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/platform/git/git_cli.dart';
import 'package:git_workspace/platform/git/local_branch_operations.dart';

void main() {
  late Directory root;
  const git = GitCli();
  const branches = LocalBranchOperations(git);
  Future<String> run(List<String> args) =>
      git.require(args, directory: root.path, failure: 'Fixture git failed');

  setUp(() async {
    root = await Directory.systemTemp.createTemp('workspace-branch-');
    await run(['init', '-b', 'main']);
    await run([
      '-c',
      'user.email=test@example.invalid',
      '-c',
      'user.name=Test',
      'commit',
      '--no-gpg-sign',
      '--allow-empty',
      '-m',
      'Start',
    ]);
    await run(['update-ref', 'refs/remotes/origin/review', 'HEAD']);
    await run(['remote', 'add', 'origin', 'https://example.invalid/repo.git']);
  });
  tearDown(() => root.delete(recursive: true));

  test('lists branches by source and checks out a tracking branch', () async {
    final refs = await branches.listBranches(root.path);
    expect(
      refs.map((item) => (item.name, item.remote)),
      containsAll([('main', null), ('review', 'origin')]),
    );
    final remote = refs.firstWhere((item) => item.remote == 'origin');
    await branches.checkoutBranch(root.path, remote);
    expect((await run(['branch', '--show-current'])).trim(), 'review');
    expect(
      (await run(['rev-parse', '--abbrev-ref', '@{upstream}'])).trim(),
      'origin/review',
    );
    await branches.checkoutBranch(
      root.path,
      refs.firstWhere((item) => item.name == 'main'),
    );
    expect((await run(['branch', '--show-current'])).trim(), 'main');
  });
}
