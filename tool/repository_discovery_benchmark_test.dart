import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/data/git/git_cli.dart';
import 'package:git_workspace/data/repositories/git/local_discovery.dart';

class _CountingGit extends GitCli {
  int commands = 0;

  @override
  Future<ProcessResult> run(List<String> args, {String? directory}) {
    commands++;
    return super.run(args, directory: directory);
  }
}

void main() {
  test('benchmark automatic discovery with large Git worktrees', () async {
    final temp = await Directory.systemTemp.createTemp('git-workspace-bench-');
    addTearDown(() => temp.delete(recursive: true));
    final git = _CountingGit();
    final first = Directory('${temp.path}/projects/first');
    final second = Directory('${temp.path}/projects/more/second');
    final hidden = Directory('${first.path}/independent');
    final descendant = Directory('${temp.path}/invalid-marker/actual');
    Future<void> createRepository(Directory folder) async {
      await folder.create(recursive: true);
      await git.require(
        ['init', '-q'],
        directory: folder.path,
        failure: 'init',
      );
    }

    for (final repo in [first, second, hidden, descendant]) {
      await createRepository(repo);
    }
    await File('${descendant.parent.path}/.git').writeAsString('invalid');
    for (final repo in [first, second]) {
      for (final section in ['src', 'build', 'node_modules']) {
        for (var i = 0; i < 40; i++) {
          final folder = await Directory('${repo.path}/$section/$i')
              .create(recursive: true);
          for (var file = 0; file < 12; file++) {
            await File('${folder.path}/$file.fixture').writeAsString('fixture');
          }
        }
      }
    }
    if (!Platform.isWindows) {
      await Link('${first.path}/loop').create(temp.path);
    }
    final samples = <int>[];
    for (var repetition = 0; repetition < 3; repetition++) {
      git.commands = 0;
      var visited = 0;
      final watch = Stopwatch()..start();
      final result = await LocalDiscovery(git).scanCheckoutFolders(
        monitoredFolders: [temp.path, second.path],
        excludes: [],
        cancelled: () => false,
        onProgress: (count) => visited = count,
      );
      watch.stop();
      samples.add(watch.elapsedMilliseconds);
      expect(
        result.folders,
        containsAll(
          [
            first.path,
            second.path,
            descendant.path,
          ].map((p) => Directory(p).resolveSymbolicLinksSync()),
        ),
      );
      expect(result.folders.toSet(), hasLength(result.folders.length));
      expect(result.skipped, 1);
      if (repetition == 2) {
        samples.sort();
        // ignore: avoid_print
        print(
          'median_ms=${samples[1]} visited=$visited git=${git.commands} discovered=${result.folders.length} skipped=${result.skipped}',
        );
      }
    }
  });
}
