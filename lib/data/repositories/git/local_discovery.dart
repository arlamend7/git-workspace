import 'dart:collection';
import 'dart:io';

import '../../../domains/repositories/contracts/repository_discovery.dart';
import '../../../domains/repositories/models/checkout.dart';
import '../../../domains/repositories/models/discovery_result.dart';
import '../../../domains/repositories/models/git_failure.dart';
import '../../../domains/repositories/models/git_remote.dart';
import '../../git/git_cli.dart';

class LocalDiscovery implements RepositoryDiscovery {
  const LocalDiscovery(this.git, {this.scanRoots});
  final GitCli git;
  final List<String>? scanRoots;

  @override
  Future<DiscoveryResult> discover(
    List<String> roots, {
    required bool recursive,
    required List<String> excludes,
  }) async {
    if (roots.isEmpty) return const DiscoveryResult([]);
    await git.require(['--version'], failure: 'Git is unavailable.');
    final pending = Queue<(Directory, int)>.of(
      roots.map((root) => (Directory(root), 0)),
    );
    final inspected = <String>{};
    final scanned = <String>{};
    final checkouts = <Checkout>[];
    final warnings = <String>[];
    while (pending.isNotEmpty) {
      final (directory, depth) = pending.removeFirst();
      try {
        final path = await directory.resolveSymbolicLinks();
        final key = Platform.isWindows ? path.toLowerCase() : path;
        final dotGit = await FileSystemEntity.type(
          '$path${Platform.pathSeparator}.git',
          followLinks: false,
        );
        if (inspected.add(key) &&
            (dotGit == FileSystemEntityType.directory ||
                dotGit == FileSystemEntityType.file)) {
          try {
            final checkout = await inspect(path);
            if (checkout == null) {
              warnings.add('Could not inspect Git checkout at $path.');
            } else {
              checkouts.add(checkout);
            }
          } on GitFailure {
            warnings.add('Could not inspect Git checkout at $path.');
          }
        }
        if ((recursive || depth == 0) && scanned.add(key)) {
          await for (final entry in Directory(path).list(followLinks: false)) {
            if (entry is! Directory) continue;
            final name = entry.uri.pathSegments
                .where((value) => value.isNotEmpty)
                .last;
            if (name == '.git' ||
                excludes.contains(name) ||
                excludes.contains(entry.path)) {
              continue;
            }
            pending.add((entry, depth + 1));
          }
        }
      } on FileSystemException {
        if (depth == 0) warnings.add('Could not scan ${directory.path}.');
      }
    }
    checkouts.sort((a, b) => a.path.compareTo(b.path));
    return DiscoveryResult(checkouts, warnings: warnings);
  }

  Future<({List<String> folders, int skipped})> scanCheckoutFolders({
    required List<String> monitoredFolders,
    required List<String> excludes,
    required bool Function() cancelled,
    required void Function(int checked) onProgress,
  }) async {
    await git.require(['--version'], failure: 'Git is unavailable.');
    final roots = [...monitoredFolders, ...?scanRoots];
    if (scanRoots == null) {
      final home =
          Platform.environment[Platform.isWindows ? 'USERPROFILE' : 'HOME'];
      if (home != null) roots.add(home);
      if (Platform.isWindows) {
        for (var letter = 65; letter <= 90 && !cancelled(); ++letter) {
          final drive = '${String.fromCharCode(letter)}:\\';
          if (await Directory(drive).exists()) roots.add(drive);
        }
      } else {
        if (Platform.isLinux && await Directory('/run/media').exists()) {
          roots.add('/run/media');
        }
        roots.add('/');
      }
    }
    final pending = Queue<Directory>();
    for (final path in roots.reversed) {
      if (cancelled()) break;
      final root = Directory(path);
      if (!root.isAbsolute) continue;
      try {
        pending.add(Directory(await root.resolveSymbolicLinks()));
      } on FileSystemException {
        // A monitored drive may have been disconnected.
      }
    }

    String key(String path) => Platform.isWindows ? path.toLowerCase() : path;
    final excluded = {
      '.git',
      ...excludes.map(key),
      if (Platform.isMacOS) ...['/System', '/dev', '/net', '/home'],
      if (Platform.isLinux) ...['/proc', '/sys', '/dev', '/run'],
    };
    final visited = <String>{};
    final folders = <String>[];
    final progress = Stopwatch()..start();
    var checked = 0;
    var skipped = 0;
    while (pending.isNotEmpty && !cancelled()) {
      final directory = pending.removeLast();
      final path = directory.path;
      final name = directory.uri.pathSegments
          .where((segment) => segment.isNotEmpty)
          .lastOrNull;
      if (excluded.contains(key(path)) ||
          (name != null && excluded.contains(key(name))) ||
          !visited.add(key(path))) {
        continue;
      }
      checked++;
      if (progress.elapsedMilliseconds >= 200) {
        onProgress(checked);
        progress.reset();
      }
      try {
        final separator = Platform.pathSeparator;
        final marker = path.endsWith(separator)
            ? '$path.git'
            : '$path$separator.git';
        final type = await FileSystemEntity.type(marker, followLinks: false);
        if (type == FileSystemEntityType.directory ||
            type == FileSystemEntityType.file) {
          try {
            await _validateRoot(path);
            folders.add(path);
          } on GitFailure {
            skipped++;
          }
        }
        await for (final entry in directory.list(followLinks: false)) {
          if (cancelled()) break;
          if (entry is Directory) pending.add(entry);
        }
      } on FileSystemException {
        skipped++;
      }
    }
    if (!cancelled()) onProgress(checked);
    folders.sort();
    return (folders: folders, skipped: skipped);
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
      if (Platform.isWindows
          ? path.toLowerCase() != root.toLowerCase()
          : path != root) {
        throw const GitFailure(
          'Select the repository root folder, rather than one of its subfolders.',
        );
      }
    } on FileSystemException {
      throw const GitFailure('Could not read the Git working tree.');
    }
  }

  Future<Checkout?> inspect(String path) async {
    final status = await git.run([
      '--no-optional-locks',
      '-c',
      'core.fsmonitor=false',
      'status',
      '--porcelain=v2',
      '--branch',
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
    return Checkout(
      path: path,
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
