import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/data/git/git_cli.dart';
import 'package:git_workspace/data/repositories/git/local_discovery.dart';
import 'package:git_workspace/data/repositories/git/local_synchronize.dart';
import 'package:git_workspace/domains/repositories/models/git_failure.dart';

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
      final failed = result.singleWhere((item) => item.remote == 'bad');
      expect(failed.error, isNotNull);
      expect(failed.failure?.command, 'git fetch -- bad');
      expect(failed.failure?.exitCode, isNot(0));
      expect(failed.failure?.output, contains('fatal:'));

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

  test(
    'pull advances a tracked branch and refuses to merge diverged history',
    () async {
      await commit(other, 'remote 2');
      await run(other, ['push', 'origin', 'main']);
      await run(other, ['branch', 'unrelated']);
      await run(other, ['push', 'origin', 'unrelated']);
      await run(local, ['remote', 'add', 'offline', '${root.path}/missing']);
      final checkout = (await const LocalDiscovery(git).inspect(local.path))!;
      await sync.pull(checkout);
      expect(
        await run(local, ['branch', '-r']),
        isNot(contains('origin/unrelated')),
      );
      expect(
        (await run(local, ['rev-parse', 'HEAD'])).trim(),
        (await run(other, ['rev-parse', 'HEAD'])).trim(),
      );
      await commit(local, 'local 3');
      await commit(other, 'remote 3');
      await run(other, ['push', 'origin', 'main']);
      final before = await run(local, ['rev-parse', 'HEAD']);
      await expectLater(sync.pull(checkout), throwsA(isA<GitFailure>()));
      expect(await run(local, ['rev-parse', 'HEAD']), before);
    },
  );

  test('confirms a freshly detected dirty checkout before pulling', () async {
    final checkout = (await const LocalDiscovery(git).inspect(local.path))!;
    expect(checkout.changedFiles, 0);
    await commit(other, 'remote change');
    await run(other, ['push', 'origin', 'main']);
    final dirty = File('${local.path}/notes.txt');
    await dirty.writeAsString('keep these notes');
    final before = await run(local, ['rev-parse', 'HEAD']);
    await sync.pullWithConfirmation(checkout, (current) async {
      expect(current.changedFiles, 1);
      return false;
    });
    expect(await run(local, ['rev-parse', 'HEAD']), before);
    await sync.pullWithConfirmation(checkout, (_) async => true);
    expect(
      await run(local, ['rev-parse', 'HEAD']),
      await run(other, ['rev-parse', 'HEAD']),
    );
    expect(await dirty.readAsString(), 'keep these notes');
  });

  test('can request confirmation before a clean fast-forward pull', () async {
    final checkout = (await const LocalDiscovery(git).inspect(local.path))!;
    final guarded = LocalSynchronize(git, confirmCleanPull: () => true);
    await commit(other, 'remote change');
    await run(other, ['push', 'origin', 'main']);
    final initialHead = await run(local, ['rev-parse', 'HEAD']);
    var prompts = 0;
    await guarded.pullWithConfirmation(checkout, (current) async {
      prompts++;
      expect(current.changedFiles, 0);
      return false;
    });
    expect(prompts, 1);
    expect(await run(local, ['rev-parse', 'HEAD']), initialHead);
    await guarded.pullWithConfirmation(checkout, (_) async => true);
    expect(
      await run(local, ['rev-parse', 'HEAD']),
      await run(other, ['rev-parse', 'HEAD']),
    );
  });
}
