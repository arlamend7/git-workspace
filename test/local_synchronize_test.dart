import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/platform/git/git_cli.dart';
import 'package:git_workspace/platform/git/local_discovery.dart';
import 'package:git_workspace/platform/git/local_synchronize.dart';

void main() {
  const git = GitCli();
  const sync = LocalSynchronize(git);
  late Directory root;
  late Directory origin;
  late Directory other;
  late Directory local;
  Future<String> run(Directory directory, List<String> args) => git.require(
    args,
    directory: directory.path,
    failure: 'Fixture Git command failed: ${args.first}',
  );
  Future<void> commit(Directory directory, String message) async {
    await run(directory, [
      '-c',
      'user.email=test@example.invalid',
      '-c',
      'user.name=Test',
      'commit',
      '--allow-empty',
      '--no-gpg-sign',
      '-m',
      message,
    ]);
  }

  setUp(() async {
    root = await Directory.systemTemp.createTemp('workspace-sync-');
    origin = await Directory('${root.path}/origin').create();
    local = Directory('${root.path}/local');
    other = Directory('${root.path}/other');
    await run(origin, ['init', '--bare', '-b', 'main']);
    await run(root, ['clone', '--', origin.path, other.path]);
    await commit(other, 'initial');
    await run(other, ['push', 'origin', 'main']);
    await run(root, ['clone', '--', origin.path, local.path]);
  });
  tearDown(() => root.delete(recursive: true));

  test(
    'fetch reports independent outcomes when one remote is unavailable',
    () async {
      await run(local, ['remote', 'add', 'bad', '${root.path}/missing']);
      await commit(other, 'remote change');
      await run(other, ['push', 'origin', 'main']);
      final checkout = (await const LocalDiscovery(git).inspect(local.path))!;
      final result = await sync.fetch(checkout);
      expect(
        result.singleWhere((item) => item.remote == 'bad').error,
        isNotNull,
      );
      expect(
        result.singleWhere((item) => item.remote == 'origin').error,
        isNull,
      );
      expect((await const LocalDiscovery(git).inspect(local.path))!.behind, 1);
      expect(
        (await sync.fetch(checkout, only: {'origin'})).single.remote,
        'origin',
      );
    },
  );
}
