import 'dart:async';
import 'dart:collection';
import 'dart:io';

import '../../../domains/repositories/contracts/repository_discovery.dart';
import '../../../domains/repositories/models/checkout.dart';
import '../../../domains/repositories/models/discovery_result.dart';
import '../../../domains/repositories/models/discovery_scan.dart';
import '../../../domains/repositories/models/discovery_exclusion.dart';
import '../../../domains/repositories/models/git_failure.dart';
import '../../../domains/repositories/models/git_remote.dart';
import '../../git/git_cli.dart';

class LocalDiscovery implements RepositoryDiscovery {
  const LocalDiscovery(
    this.git, {
    this.scanRoots,
    this.deepScan,
    this.skipCommonDirectories,
  });
  final GitCli git;
  final List<String>? scanRoots;
  final bool Function()? deepScan;
  final bool Function()? skipCommonDirectories;

  @override
  Future<DiscoveryResult> discover(
    List<String> roots, {
    required bool recursive,
    required List<String> excludes,
  }) async {
    if (roots.isEmpty) return const DiscoveryResult([]);
    final checkouts = <Checkout>[];
    final warnings = <String>[];
    await _walk(
      roots,
      excludes: excludes,
      recursive: recursive,
      onCheckout: (path) async {
        final checkout = await inspect(path);
        if (checkout == null) {
          throw const GitFailure('Could not read the Git working tree.');
        }
        checkouts.add(checkout);
      },
      onSkipped: warnings.add,
    );
    checkouts.sort((a, b) => a.path.compareTo(b.path));
    return DiscoveryResult(checkouts, warnings: warnings);
  }

  Future<({List<String> folders, int skipped})> scanCheckoutFolders({
    required List<String> monitoredFolders,
    required List<String> excludes,
    required bool Function() cancelled,
    required void Function(int checked) onProgress,
  }) async {
    final folders = <String>[];
    var skipped = 0;
    await _walk(
      [...monitoredFolders, ...?scanRoots],
      excludes: [
        ...excludes,
        if (Platform.isMacOS) ...['/System', '/dev', '/net', '/home'],
        if (Platform.isLinux) ...['/proc', '/sys', '/dev', '/run'],
      ],
      recursive: true,
      cancelled: cancelled,
      onProgress: onProgress,
      onCheckout: (path) async => folders.add(path),
      onSkipped: (_) => skipped++,
    );
    folders.sort();
    return (folders: folders, skipped: skipped);
  }

  Future<DiscoveryResults> scanRepositories(
    DiscoveryScan scan, {
    required bool Function() cancelled,
    required void Function(DiscoveryProgress progress) onProgress,
  }) async {
    final checkouts = <String, Checkout>{};
    final folderCounts = <String, int>{};
    final visited = <String>{};
    final listed = <String>{};
    var directories = 0;
    var excluded = 0;
    var skipped = 0;
    final clock = Stopwatch()..start();

    void report(String? path, {bool immediately = false}) {
      if (!immediately && clock.elapsedMilliseconds < 150) return;
      onProgress((
        currentPath: path,
        directories: directories,
        found: checkouts.length,
        excluded: excluded,
        folderCounts: Map.unmodifiable(folderCounts),
      ));
      clock.reset();
    }

    final exclusions = [
      ...scan.exclusions.map(DiscoveryExclusion.new),
      if (Platform.isMacOS)
        for (final path in ['/System', '/dev', '/net', '/home'])
          DiscoveryExclusion(path),
      if (Platform.isLinux)
        for (final path in ['/proc', '/sys', '/dev', '/run'])
          DiscoveryExclusion(path),
    ];
    for (final root in scan.folders) {
      if (cancelled()) break;
      folderCounts[root] = 0;
      report(root, immediately: true);
      await _walk(
        [root],
        excludes: const [],
        recursive: true,
        deepOverride: scan.deep,
        scanSubmodules: scan.includeSubmodules,
        runExclusions: exclusions,
        visitedPaths: visited,
        listedPaths: listed,
        cancelled: cancelled,
        onDirectory: (path) {
          directories++;
          report(path);
        },
        onExcluded: () => excluded++,
        onCheckout: (path) async {
          final checkout = await inspect(path, includeUntracked: false);
          if (checkout == null) {
            throw const GitFailure('Could not read the Git working tree.');
          }
          if (!scan.includeSubmodules &&
              checkout.kind == CheckoutKind.submodule) {
            return;
          }
          checkouts[path] = checkout;
          folderCounts[root] = folderCounts[root]! + 1;
          report(path);
        },
        onSkipped: (_) => skipped++,
      );
      if (!cancelled()) report(null, immediately: true);
    }
    final sorted = checkouts.values.toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    return (checkouts: sorted, skipped: skipped);
  }

  static bool _neverCancelled() => false;

  static String _pathKey(String path) =>
      Platform.isWindows ? path.toLowerCase() : path;

  static String _childPath(String parent, String child) {
    final separator = Platform.pathSeparator;
    return parent.endsWith(separator)
        ? '$parent$child'
        : '$parent$separator$child';
  }

  Future<Iterable<String>> _trackedSubmodulePaths(
    String root,
    bool Function() cancelled,
  ) async {
    final metadata = _childPath(root, '.gitmodules');
    if (await FileSystemEntity.type(metadata, followLinks: false) !=
            FileSystemEntityType.file ||
        cancelled()) {
      return const [];
    }

    final config = await git.run([
      'config',
      '--no-includes',
      '--null',
      '--file',
      metadata,
      '--get-regexp',
      r'^submodule\..*\.path$',
    ], directory: root);
    if (config.exitCode != 0 || cancelled()) return const [];

    final candidates = <String>{};
    for (final entry in (config.stdout as String).split('\u0000')) {
      final separator = entry.indexOf('\n');
      if (separator < 0) continue;
      final value = entry.substring(separator + 1);
      final segments = value.split('/');
      if (value.contains('\\') ||
          value.contains(':') ||
          segments.any(
            (part) =>
                part.isEmpty ||
                part == '.' ||
                part == '..' ||
                _pathKey(part) == '.git',
          )) {
        continue;
      }
      candidates.add(value);
    }
    if (candidates.isEmpty || cancelled()) return const [];

    final index = await git.run([
      '--literal-pathspecs',
      'ls-files',
      '--stage',
      '-z',
      '--',
      ...candidates,
    ], directory: root);
    if (index.exitCode != 0) return const [];
    final tracked = <String>{};
    for (final entry in (index.stdout as String).split('\u0000')) {
      if (!entry.startsWith('160000 ')) continue;
      final fields = entry.indexOf('\t');
      if (fields < 0 || !entry.substring(0, fields).endsWith(' 0')) continue;
      final path = entry.substring(fields + 1);
      if (candidates.contains(path)) tracked.add(path);
    }
    return tracked;
  }

  Future<void> _walk(
    List<String> roots, {
    required List<String> excludes,
    required bool recursive,
    required Future<void> Function(String path) onCheckout,
    required void Function(String message) onSkipped,
    bool Function() cancelled = _neverCancelled,
    void Function(int checked)? onProgress,
    void Function(String path)? onDirectory,
    void Function()? onExcluded,
    bool? deepOverride,
    bool scanSubmodules = true,
    List<DiscoveryExclusion>? runExclusions,
    Set<String>? visitedPaths,
    Set<String>? listedPaths,
  }) async {
    if (cancelled()) return;
    await git.require(['--version'], failure: 'Git is unavailable.');
    final excluded = {'.git', ...excludes.map(_pathKey)};
    final commonNames =
        runExclusions != null || skipCommonDirectories?.call() == false
        ? const <String>{}
        : commonDiscoveryExclusions.map(_pathKey).toSet();
    final deep = recursive && (deepOverride ?? deepScan?.call() ?? false);
    final pending =
        Queue<
          ({Directory directory, String? root, int depth, bool candidateOnly})
        >.of(
          roots.map(
            (root) => (
              directory: Directory(root),
              root: null,
              depth: 0,
              candidateOnly: false,
            ),
          ),
        );
    final visited = visitedPaths ?? <String>{};
    final listed = listedPaths ?? <String>{};
    final progress = Stopwatch()..start();
    var checked = 0;

    bool isExcluded(Directory directory, {required bool explicitRoot}) {
      final name = directory.uri.pathSegments
          .where((segment) => segment.isNotEmpty)
          .lastOrNull;
      return (runExclusions?.any(
                (rule) => rule.matches(
                  directory.path,
                  ignoreCase: Platform.isWindows,
                ),
              ) ??
              false) ||
          excluded.contains(_pathKey(directory.path)) ||
          (name != null &&
              (excluded.contains(_pathKey(name)) ||
                  !explicitRoot && commonNames.contains(_pathKey(name))));
    }

    final listings =
        <
          ({
            StreamIterator<FileSystemEntity> entries,
            Directory folder,
            String root,
            int depth,
          })
        >[];
    try {
      while ((pending.isNotEmpty || listings.isNotEmpty) && !cancelled()) {
        if (pending.isEmpty) {
          final listing = listings.last;
          try {
            if (await listing.entries.moveNext()) {
              final entry = listing.entries.current;
              if (!cancelled() && entry is Directory) {
                if (isExcluded(entry, explicitRoot: false)) {
                  if (_pathKey(
                        entry.uri.pathSegments
                            .where((part) => part.isNotEmpty)
                            .last,
                      ) !=
                      '.git') {
                    onExcluded?.call();
                  }
                  continue;
                }
                pending.add((
                  directory: entry,
                  root: listing.root,
                  depth: listing.depth + 1,
                  candidateOnly: false,
                ));
              }
              continue;
            }
          } on FileSystemException {
            if (onProgress != null ||
                onDirectory != null ||
                listing.depth == 0) {
              onSkipped('Could not scan ${listing.folder.path}.');
            }
          }
          listings.removeLast();
          await listing.entries.cancel();
          continue;
        }

        final (:directory, :root, :depth, :candidateOnly) = pending
            .removeFirst();
        try {
          if (isExcluded(directory, explicitRoot: root == null)) {
            onExcluded?.call();
            continue;
          }
          final path = await directory.resolveSymbolicLinks();
          final key = _pathKey(path);
          final folder = Directory(path);
          if (cancelled()) break;
          if (isExcluded(folder, explicitRoot: root == null)) {
            onExcluded?.call();
            continue;
          }
          if (root != null && !key.startsWith(_childPath(root, ''))) continue;

          if (visited.add(key)) {
            checked++;
            onDirectory?.call(path);
            if (progress.elapsedMilliseconds >= 200) {
              onProgress?.call(checked);
              progress.reset();
            }
            final marker = await FileSystemEntity.type(
              _childPath(path, '.git'),
              followLinks: false,
            );
            if (marker == FileSystemEntityType.file ||
                marker == FileSystemEntityType.directory) {
              var valid = false;
              try {
                if (cancelled()) break;
                await _validateRoot(path);
                valid = true;
                if (cancelled()) break;
                await onCheckout(path);
              } on GitFailure {
                onSkipped('Could not inspect Git checkout at $path.');
              }
              if (valid && !deep) {
                listed.add(key);
                if (recursive && scanSubmodules && !cancelled()) {
                  for (final submodule in await _trackedSubmodulePaths(
                    path,
                    cancelled,
                  )) {
                    if (cancelled()) break;
                    var child = path;
                    var eligible = true;
                    for (final segment in submodule.split('/')) {
                      child = _childPath(child, segment);
                      if (isExcluded(Directory(child), explicitRoot: false) ||
                          await FileSystemEntity.type(
                                child,
                                followLinks: false,
                              ) !=
                              FileSystemEntityType.directory) {
                        eligible = false;
                        break;
                      }
                    }
                    if (!eligible || cancelled()) continue;
                    final marker = await FileSystemEntity.type(
                      _childPath(child, '.git'),
                      followLinks: false,
                    );
                    if (marker == FileSystemEntityType.directory ||
                        marker == FileSystemEntityType.file) {
                      pending.add((
                        directory: Directory(child),
                        root: key,
                        depth: depth + 1,
                        candidateOnly: true,
                      ));
                    }
                  }
                }
                continue;
              }
            }
          }

          if (!candidateOnly && (recursive || depth == 0) && listed.add(key)) {
            listings.add((
              entries: StreamIterator(folder.list(followLinks: false)),
              folder: folder,
              root: root ?? key,
              depth: depth,
            ));
          }
        } on FileSystemException {
          if (onProgress != null || onDirectory != null || depth == 0) {
            onSkipped('Could not scan ${directory.path}.');
          }
        }
      }
    } finally {
      for (final listing in listings.reversed) {
        await listing.entries.cancel();
      }
    }
    if (!cancelled()) onProgress?.call(checked);
  }

  Future<Checkout> validateCheckout(String selection) async {
    late final String path;
    try {
      final directory = Directory(selection);
      if (!directory.isAbsolute || !await directory.exists()) {
        throw const GitFailure('Choose an existing folder.');
      }
      path = await directory.resolveSymbolicLinks();
    } on FileSystemException {
      throw const GitFailure('Could not read the selected folder.');
    }

    await _validateRoot(path);
    final checkout = await inspect(path);
    if (checkout == null) {
      throw const GitFailure('Could not read the Git working tree.');
    }
    return checkout;
  }

  Future<void> _validateRoot(String path) async {
    final result = await git.run([
      'rev-parse',
      '--show-toplevel',
    ], directory: path);
    if (result.exitCode != 0) {
      throw const GitFailure(
        'Select a folder that contains a Git working tree.',
      );
    }
    try {
      final top = (result.stdout as String).replaceFirst(RegExp(r'\r?\n$'), '');
      final root = await Directory(top).resolveSymbolicLinks();
      if (_pathKey(path) != _pathKey(root)) {
        throw const GitFailure(
          'Select the repository root folder, rather than one of its subfolders.',
        );
      }
    } on FileSystemException {
      throw const GitFailure('Could not read the Git working tree.');
    }
  }

  Future<
    ({CheckoutKind kind, String? gitDirectory, String? gitCommonDirectory})
  >
  _gitMetadata(String path) async {
    final marker = _childPath(path, '.git');
    if (await FileSystemEntity.type(marker, followLinks: false) !=
        FileSystemEntityType.file) {
      return (
        kind: CheckoutKind.standard,
        gitDirectory: marker,
        gitCommonDirectory: marker,
      );
    }

    final result = await git.run([
      'rev-parse',
      '--path-format=absolute',
      '--absolute-git-dir',
      '--git-common-dir',
      '--show-superproject-working-tree',
    ], directory: path);
    final lines = (result.stdout as String)
        .replaceFirst(RegExp(r'\r?\n$'), '')
        .split(RegExp(r'\r?\n'));
    if (result.exitCode != 0 ||
        lines.length < 2 ||
        lines.length > 3 ||
        lines.any((line) => !Directory(line).isAbsolute)) {
      return (
        kind: CheckoutKind.separateGitDirectory,
        gitDirectory: null,
        gitCommonDirectory: null,
      );
    }
    // Git for Windows emits forward slashes even for absolute metadata paths.
    if (Platform.isWindows) {
      for (var i = 0; i < 2; i++) {
        lines[i] = lines[i].replaceAll('/', Platform.pathSeparator);
      }
    }
    final kind = lines.length == 3
        ? CheckoutKind.submodule
        : _pathKey(lines[0]) == _pathKey(lines[1])
        ? CheckoutKind.separateGitDirectory
        : CheckoutKind.linkedWorktree;
    return (kind: kind, gitDirectory: lines[0], gitCommonDirectory: lines[1]);
  }

  Future<Checkout?> inspect(String path, {bool includeUntracked = true}) async {
    final status = await git.run([
      '--no-optional-locks',
      '-c',
      'core.fsmonitor=false',
      'status',
      '--porcelain=v2',
      '--branch',
      if (!includeUntracked) '--untracked-files=no',
      '-z',
    ], directory: path);
    if (status.exitCode != 0) return null;
    String? branch;
    String? upstream;
    int? ahead;
    int? behind;
    var changed = 0;
    var skipRenameSource = false;
    for (final entry in (status.stdout as String).split('\u0000')) {
      if (skipRenameSource) {
        skipRenameSource = false;
        continue;
      }
      if (entry.startsWith('# branch.head ')) {
        final name = entry.substring('# branch.head '.length);
        if (name != '(detached)') branch = name;
      } else if (entry.startsWith('# branch.upstream ')) {
        upstream = entry.substring('# branch.upstream '.length);
      } else if (entry.startsWith('# branch.ab ')) {
        final numbers = RegExp(r'^# branch\.ab \+(\d+) -(\d+)$')
            .firstMatch(entry);
        ahead = int.tryParse(numbers?.group(1) ?? '');
        behind = int.tryParse(numbers?.group(2) ?? '');
      } else if (RegExp(r'^[12u?] ').hasMatch(entry)) {
        changed++;
        skipRenameSource = entry.startsWith('2 ');
      }
    }
    final names = await git.require(
      ['remote'],
      directory: path,
      failure: 'Could not read Git remotes.',
    );
    final remotes = <GitRemote>[];
    for (final name
        in names
            .split('\n')
            .map((name) => name.trim())
            .where((name) => name.isNotEmpty)) {
      final result = await git.run([
        'remote',
        'get-url',
        '--',
        name,
      ], directory: path);
      if (result.exitCode != 0) continue;
      final url = (result.stdout as String).trim();
      final parsed = Uri.tryParse(url);
      if (parsed?.hasAuthority == true && parsed!.userInfo.contains(':')) {
        remotes.add(GitRemote(name, ''));
      } else {
        remotes.add(GitRemote(name, url));
      }
    }
    String? upstreamRemote;
    if (branch != null && upstream != null) {
      final config = await git.run([
        'config',
        '--get',
        'branch.$branch.remote',
      ], directory: path);
      if (config.exitCode == 0) {
        upstreamRemote = (config.stdout as String).trimRight();
      }
    }
    final metadata = await _gitMetadata(path);
    return Checkout(
      path: path,
      kind: metadata.kind,
      gitDirectory: metadata.gitDirectory,
      gitCommonDirectory: metadata.gitCommonDirectory,
      name: Directory(path).uri.pathSegments
          .where((part) => part.isNotEmpty)
          .last,
      branch: branch,
      changedFiles: changed,
      ahead: ahead,
      behind: behind,
      upstream: upstream,
      upstreamRemote: upstreamRemote,
      remotes: remotes,
    );
  }
}
