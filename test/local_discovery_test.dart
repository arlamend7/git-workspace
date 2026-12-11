import 'package:git_workspace/domains/repositories/models/discovery_scan.dart';

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/data/git/git_cli.dart';
import 'package:git_workspace/data/repositories/git/local_discovery.dart';
import 'package:git_workspace/domains/repositories/models/git_failure.dart';
import 'package:git_workspace/domains/repositories/models/checkout.dart';

class _StoppingGit extends GitCli {
  int validations = 0;
  bool get cancelled => validations >= 2;

  @override
  Future<ProcessResult> run(List<String> args, {String? directory}) async {
    final result = await super.run(args, directory: directory);
    if (args.first == 'rev-parse') validations++;
    return result;
  }
}

void main() {
  test('finds linked worktrees, nested roots, dirty state and reports missing folders', () async {
    final root = await Directory.systemTemp.createTemp('git-workspace-test-');
    addTearDown(() => root.delete(recursive: true));
    final primary = Directory('${root.path}/nested/répo');
    await primary.create(recursive: true);
    const git = GitCli();
    Future<void> run(List<String> args) async => git.require(
      args,
      directory: primary.path,
      failure: 'Fixture Git command failed.',
    );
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
    await File('${primary.path}/new file').writeAsString('example');
    await run(['remote', 'add', 'origin', 'https://example.invalid/repo.git']);
    final linked = '${root.path}/linked';
    await run(['worktree', 'add', '--detach', linked]);
    final discovery = LocalDiscovery(git);
    expect((await discovery.validateCheckout(primary.path)).name, 'répo');
    final checkedLinked = await discovery.validateCheckout(linked);
    expect(checkedLinked.name, 'linked');
    expect(checkedLinked.kind, CheckoutKind.linkedWorktree);
    expect(
      checkedLinked.gitCommonDirectory,
      (await discovery.validateCheckout(primary.path)).gitDirectory,
    );
    await expectLater(
      discovery.validateCheckout(root.path),
      throwsA(isA<GitFailure>()),
    );
    final child = await Directory('${primary.path}/subfolder').create();
    await expectLater(
      discovery.validateCheckout(child.path),
      throwsA(isA<GitFailure>()),
    );

    final result = await discovery.discover(
      [root.path, primary.path, '${root.path}/missing'],
      recursive: true,
      excludes: [],
    );
    expect(result.checkouts, hasLength(2));
    final first = result.checkouts.singleWhere((repo) => repo.name == 'répo');
    expect(first.branch, 'main');
    expect(first.changedFiles, 1);
    expect(first.remotes.single.name, 'origin');
    expect(
      result.checkouts.singleWhere((repo) => repo.name == 'linked').branch,
      isNull,
    );
    expect(result.warnings, hasLength(1));
    final invalid = await Directory('${root.path}/invalid').create();
    await File('${invalid.path}/.git').writeAsString('broken Git metadata');
    final partial = await discovery.discover(
      [root.path],
      recursive: true,
      excludes: [],
    );
    expect(partial.checkouts, hasLength(2));
    expect(partial.warnings.single, contains('Could not inspect Git checkout'));

    final scanner = LocalDiscovery(git, scanRoots: [root.path]);
    var checked = 0;
    final found = await scanner.scanCheckoutFolders(
      monitoredFolders: [primary.path],
      excludes: [],
      cancelled: () => false,
      onProgress: (value) => checked = value,
    );
    expect(
      found.folders,
      unorderedEquals([
        await primary.resolveSymbolicLinks(),
        await Directory(linked).resolveSymbolicLinks(),
      ]),
    );
    expect(found.skipped, 1);
    expect(checked, greaterThan(2));
    final excluded = await scanner.scanCheckoutFolders(
      monitoredFolders: [],
      excludes: ['nested'],
      cancelled: () => false,
      onProgress: (_) {},
    );
    expect(
      excluded.folders.single,
      await Directory(linked).resolveSymbolicLinks(),
    );
    final cancelled = await scanner.scanCheckoutFolders(
      monitoredFolders: [],
      excludes: [],
      cancelled: () => true,
      onProgress: (_) => fail('Canceled scans must not publish progress.'),
    );
    expect(cancelled.folders, isEmpty);

    final shallow = await discovery.discover(
      [root.path],
      recursive: false,
      excludes: ['linked'],
    );
    expect(shallow.checkouts, isEmpty);
  });

  test(
    'prunes validated worktrees and continues beneath invalid markers',
    () async {
      final root = await Directory.systemTemp.createTemp(
        'git-workspace-boundary-',
      );
      addTearDown(() => root.delete(recursive: true));
      const git = GitCli();
      Future<String> init(String relative) async {
        final folder = await Directory('${root.path}/$relative')
            .create(recursive: true);
        await git.require(
          ['init', '-q'],
          directory: folder.path,
          failure: 'init',
        );
        return folder.resolveSymbolicLinks();
      }

      final boundary = await init('project');
      final nested = await init('project/nested');
      final descendant = await init('broken/descendant');
      await File('${root.path}/broken/.git').writeAsString('invalid');
      const discovery = LocalDiscovery(git);
      final result = await discovery.discover(
        [root.path],
        recursive: true,
        excludes: [],
      );
      expect(
        result.checkouts.map((checkout) => checkout.path),
        unorderedEquals([boundary, descendant]),
      );

      final explicit = await discovery.discover(
        [root.path, nested],
        recursive: true,
        excludes: [],
      );
      expect(
        explicit.checkouts.map((checkout) => checkout.path),
        unorderedEquals([boundary, descendant, nested]),
      );
      final excluded = await discovery.discover(
        [root.path, nested],
        recursive: true,
        excludes: ['nested'],
      );
      expect(
        excluded.checkouts.map((checkout) => checkout.path),
        unorderedEquals([boundary, descendant]),
      );

      final folders = await discovery.scanCheckoutFolders(
        monitoredFolders: [root.path],
        excludes: [],
        cancelled: () => false,
        onProgress: (_) {},
      );
      expect(folders.folders, unorderedEquals([boundary, descendant]));
      expect(folders.skipped, 1);
    },
  );

  test('deep discovery finds nested repositories with configurable default exclusions', () async {
    final root = await Directory.systemTemp.createTemp('git-workspace-deep-');
    addTearDown(() => root.delete(recursive: true));
    const git = GitCli();
    Future<String> init(String relative) async {
      final folder = await Directory('${root.path}/$relative')
          .create(recursive: true);
      await git.require(
        ['init', '-q'],
        directory: folder.path,
        failure: 'init',
      );
      return folder.resolveSymbolicLinks();
    }

    final project = await init('project');
    final nested = await init('project/independent');
    final build = await init('project/build');
    var skipCommon = true;
    final discovery = LocalDiscovery(
      git,
      deepScan: () => true,
      skipCommonDirectories: () => skipCommon,
    );
    Future<Set<String>> paths(
      List<String> roots, {
      List<String> excludes = const [],
    }) async => (await discovery.discover(
      roots,
      recursive: true,
      excludes: excludes,
    )).checkouts.map((repo) => repo.path).toSet();

    expect(await paths([root.path]), {project, nested});
    expect(await paths([root.path, build]), {project, nested, build});
    expect(await paths([root.path, build], excludes: ['build']), {
      project,
      nested,
    });
    skipCommon = false;
    expect(await paths([root.path]), {project, nested, build});
  });

  test('discovers initialized gitlink submodules without scanning ordinary nested folders', () async {
    final root = await Directory.systemTemp.createTemp(
      'git-workspace-submodules-',
    );
    addTearDown(() => root.delete(recursive: true));
    const git = GitCli();
    Future<void> run(String directory, List<String> args) => git.require(
      args,
      directory: directory,
      failure: 'fixture Git command failed',
    );

    final source = await Directory('${root.path}/fixture source').create();
    final parent = await Directory('${root.path}/project').create();
    await run(source.path, ['init', '-q']);
    await run(source.path, [
      '-c',
      'user.name=Tester',
      '-c',
      'user.email=test@example.invalid',
      'commit',
      '--no-gpg-sign',
      '--allow-empty',
      '-m',
      'fixture',
    ]);
    await run(parent.path, ['init', '-q']);
    await run(parent.path, [
      '-c',
      'protocol.file.allow=always',
      'submodule',
      'add',
      '--',
      source.path,
      'modules/real',
    ]);
    final ordinary = await Directory('${parent.path}/modules/ordinary')
        .create();
    await run(ordinary.path, ['init', '-q']);
    await run(parent.path, [
      'config',
      '-f',
      '.gitmodules',
      'submodule.untracked.path',
      'modules/ordinary',
    ]);
    await run(parent.path, [
      'config',
      '-f',
      '.gitmodules',
      'submodule.outside.path',
      '../fixture source',
    ]);

    const discovery = LocalDiscovery(git);
    Future<Set<String>> scan(List<String> excludes) async =>
        (await discovery.discover(
          [parent.path],
          recursive: true,
          excludes: excludes,
        )).checkouts.map((repo) => repo.name).toSet();

    expect(await scan([]), {'project', 'real'});
    expect(
      (await discovery.validateCheckout('${parent.path}/modules/real')).kind,
      CheckoutKind.submodule,
    );
    expect(await scan(['modules']), {'project'});

    Future<Set<String>> review({
      required bool deep,
      required bool submodules,
    }) async {
      final result = await discovery.scanRepositories(
        DiscoveryScan(
          folders: [parent.path],
          exclusions: const [],
          deep: deep,
          includeSubmodules: submodules,
        ),
        cancelled: () => false,
        onProgress: (_) {},
      );
      return result.checkouts.map((checkout) => checkout.name).toSet();
    }

    expect(await review(deep: false, submodules: true), {'project', 'real'});
    expect(await review(deep: false, submodules: false), {'project'});
    expect(await review(deep: true, submodules: false), {
      'project',
      'ordinary',
    });
  });

  test('classifies separate Git metadata and rejects bare repositories as checkouts', () async {
    final temp = await Directory.systemTemp.createTemp(
      'git-workspace-repository-kinds-',
    );
    addTearDown(() => temp.delete(recursive: true));
    const git = GitCli();
    final worktree = await Directory('${temp.path}/checkout').create();
    final bare = await Directory('${temp.path}/bare').create();
    await git.require(
      ['init', '-q', '--separate-git-dir', '${temp.path}/metadata'],
      directory: worktree.path,
      failure: 'fixture separate Git init failed',
    );
    await git.require(
      ['init', '-q', '--bare'],
      directory: bare.path,
      failure: 'fixture bare init failed',
    );
    const discovery = LocalDiscovery(git);
    final checkout = await discovery.validateCheckout(worktree.path);
    expect(checkout.kind, CheckoutKind.separateGitDirectory);
    expect(
      checkout.gitDirectory,
      await Directory('${temp.path}/metadata').resolveSymbolicLinks(),
    );
    expect(checkout.gitDirectory, checkout.gitCommonDirectory);
    await expectLater(
      discovery.validateCheckout(bare.path),
      throwsA(isA<GitFailure>()),
    );
  });

  test('stopping an active scan preserves completed candidates and stops scheduling Git work', () async {
    final temp = await Directory.systemTemp.createTemp('git-workspace-cancel-');
    addTearDown(() => temp.delete(recursive: true));
    final paths = <String>[];
    for (final name in ['first', 'second', 'third']) {
      final folder = await Directory('${temp.path}/$name').create();
      const git = GitCli();
      await git.require(
        ['init', '-q'],
        directory: folder.path,
        failure: 'fixture init failed',
      );
      paths.add(await folder.resolveSymbolicLinks());
    }
    final git = _StoppingGit();
    final discovery = LocalDiscovery(git);
    final result = await discovery.scanCheckoutFolders(
      monitoredFolders: paths,
      excludes: [],
      cancelled: () => git.cancelled,
      onProgress: (count) => expect(git.cancelled, isFalse),
    );
    expect(git.validations, 2);
    expect(result.folders, [paths.first]);
    final restarted = await discovery.scanCheckoutFolders(
      monitoredFolders: paths,
      excludes: [],
      cancelled: () => false,
      onProgress: (_) {},
    );
    expect(restarted.folders, unorderedEquals(paths));
  });

  test('interactive discovery reports real counts and applies glob and regex exclusions', () async {
    final root = await Directory.systemTemp.createTemp(
      'git-workspace-patterns-',
    );
    addTearDown(() => root.delete(recursive: true));
    final other = await Directory('${root.path}/other').create();
    final source = await Directory('${root.path}/source').create();
    const git = GitCli();
    for (final name in [
      'keep',
      'group/cache/nested',
      'temp-fixture',
      'build',
    ]) {
      final project = await Directory('${source.path}/$name')
          .create(recursive: true);
      await git.require(
        ['init', '-q'],
        directory: project.path,
        failure: 'fixture init',
      );
    }
    await git.require(
      ['init', '-q'],
      directory: other.path,
      failure: 'fixture init',
    );
    final progress = <DiscoveryProgress>[];
    final results = await const LocalDiscovery(git).scanRepositories(
      DiscoveryScan(
        folders: [source.path, other.path],
        exclusions: const ['**/cache/**', '^temp-.*', 'build/'],
        deep: true,
        includeSubmodules: true,
      ),
      cancelled: () => false,
      onProgress: progress.add,
    );
    expect(
      results.checkouts.map((project) => project.name),
      unorderedEquals(['keep', 'other']),
    );
    expect(results.skipped, 0);
    expect(progress.last.excluded, 3);
    expect(progress.last.found, 2);
    expect(progress.last.folderCounts, {source.path: 1, other.path: 1});
    expect(progress.last.currentPath, isNull);
  });
}
