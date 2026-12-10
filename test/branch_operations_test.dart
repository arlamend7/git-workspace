import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/data/git/git_cli.dart';
import 'package:git_workspace/data/repositories/git/local_branch_operations.dart';
import 'package:git_workspace/domains/repositories/models/git_failure.dart';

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
    expect(refs.where((ref) => ref.isCurrent).single.name, 'main');
    final remote = refs.firstWhere((item) => item.remote == 'origin');
    await branches.checkoutBranch(root.path, remote);
    expect((await run(['branch', '--show-current'])).trim(), 'review');
    final checkedOut = await branches.listBranches(root.path);
    expect(
      checkedOut.where((ref) => ref.isCurrent).single.fullName,
      'refs/heads/review',
    );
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

  test('creates without checkout, optionally switches, rejects duplicate and invalid names', () async {
    await branches.createBranch(
      root.path,
      'feature/new',
      'refs/heads/main',
      checkout: false,
    );
    expect((await run(['branch', '--show-current'])).trim(), 'main');
    await branches.createBranch(
      root.path,
      'feature/next',
      'refs/heads/feature/new',
      checkout: true,
    );
    expect((await run(['branch', '--show-current'])).trim(), 'feature/next');
    await expectLater(
      branches.createBranch(root.path, 'feature/new', 'HEAD', checkout: true),
      throwsA(isA<GitFailure>()),
    );
    await expectLater(
      branches.createBranch(root.path, 'bad..name', 'HEAD', checkout: false),
      throwsA(isA<GitFailure>()),
    );
  });
}
