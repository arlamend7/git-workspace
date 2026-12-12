import 'dart:io';

import '../../domains/repositories/contracts/repository_launcher.dart';
import '../../domains/repositories/models/git_failure.dart';

Future<List<RepositoryApp>> installedRepositoryApps(
  RepositoryTarget target,
) async => [
  for (final app in await _findApps(target)) (id: app.id, label: app.label),
];

Future<void> launchRepository(
  String path,
  RepositoryTarget target, {
  String? preferredApp,
}) async {
  final directory = Directory(path);
  if (!directory.isAbsolute || !await directory.exists()) {
    throw const GitFailure('The repository folder is unavailable.');
  }
  final absolutePath = directory.path;
  final (executable, arguments) = target == RepositoryTarget.folder
      ? (
          switch (Platform.operatingSystem) {
            'macos' => '/usr/bin/open',
            'windows' => 'explorer.exe',
            'linux' => 'xdg-open',
            _ => throw const GitFailure(
              'Desktop launch is unavailable on this platform.',
            ),
          },
          [absolutePath],
        )
      : await _appCommand(target, preferredApp, absolutePath);

  final failure = switch (target) {
    RepositoryTarget.folder => 'Could not open the system file manager.',
    RepositoryTarget.terminal => 'Could not open the selected terminal.',
    RepositoryTarget.editor => 'Could not open the selected editor.',
  };
  try {
    if (Platform.isMacOS) {
      final result = await Process.run(executable, arguments);
      if (result.exitCode != 0) throw GitFailure(failure);
    } else {
      await Process.start(
        executable,
        arguments,
        workingDirectory: absolutePath,
        mode: ProcessStartMode.detached,
      );
    }
  } on ProcessException {
    throw GitFailure(failure);
  }
}

typedef _App = ({String id, String label, String path});

Future<(String, List<String>)> _appCommand(
  RepositoryTarget target,
  String? preference,
  String path,
) async {
  final apps = await _findApps(target);
  final app = preference == null
      ? apps.firstOrNull
      : apps.where((app) => app.id == preference).firstOrNull;
  if (app == null) {
    throw GitFailure(
      target == RepositoryTarget.terminal
          ? 'No selected terminal is available. Check Settings → Integrations.'
          : 'No selected editor is available. Check Settings → Integrations.',
    );
  }
  if (Platform.isMacOS) {
    final target = switch (app.id) {
      'warp' => Uri(
        scheme: 'warp',
        host: 'action',
        path: '/new_window',
        query: 'path=${Uri.encodeComponent(path)}',
      ).toString(),
      'xcode' => await _xcodeTarget(path),
      _ => path,
    };
    return ('/usr/bin/open', ['-a', app.path, target]);
  }
  return (
    app.path,
    switch (app.id) {
      'windows-terminal' => ['-d', path],
      'gnome-terminal' => ['--working-directory=$path'],
      _ when target == RepositoryTarget.editor => [path],
      _ => <String>[],
    },
  );
}

Future<List<_App>> _findApps(RepositoryTarget target) async {
  final environment = Platform.environment;
  final windows = Platform.isWindows;
  final pathFolders = (environment['PATH'] ?? '').split(windows ? ';' : ':');
  final candidates = switch ((Platform.operatingSystem, target)) {
    ('macos', RepositoryTarget.terminal) => [
      (
        'terminal',
        'Terminal.app',
        ['/System/Applications/Utilities/Terminal.app'],
      ),
      ('iterm', 'iTerm2', _macApplications('iTerm.app', environment)),
      ('warp', 'Warp', _macApplications('Warp.app', environment)),
    ],
    ('macos', RepositoryTarget.editor) => [
      (
        'vscode',
        'Visual Studio Code',
        _macApplications('Visual Studio Code.app', environment),
      ),
      ('xcode', 'Xcode', _macApplications('Xcode.app', environment)),
      ('cursor', 'Cursor', _macApplications('Cursor.app', environment)),
    ],
    ('windows', RepositoryTarget.terminal) => [
      (
        'windows-terminal',
        'Windows Terminal',
        [
          if (environment['LOCALAPPDATA'] case final root?)
            '$root/Microsoft/WindowsApps/wt.exe',
          ..._onPath('wt.exe', pathFolders),
        ],
      ),
    ],
    ('windows', RepositoryTarget.editor) => [
      (
        'vscode',
        'Visual Studio Code',
        [
          if (environment['LOCALAPPDATA'] case final root?)
            '$root/Programs/Microsoft VS Code/Code.exe',
          if (environment['ProgramFiles'] case final root?)
            '$root/Microsoft VS Code/Code.exe',
          ..._onPath('Code.exe', pathFolders),
        ],
      ),
      (
        'cursor',
        'Cursor',
        [
          if (environment['LOCALAPPDATA'] case final root?)
            '$root/Programs/cursor/Cursor.exe',
          ..._onPath('Cursor.exe', pathFolders),
        ],
      ),
    ],
    ('linux', RepositoryTarget.terminal) => [
      (
        'x-terminal-emulator',
        'System terminal',
        _onPath('x-terminal-emulator', pathFolders),
      ),
      (
        'gnome-terminal',
        'GNOME Terminal',
        _onPath('gnome-terminal', pathFolders),
      ),
    ],
    ('linux', RepositoryTarget.editor) => [
      ('vscode', 'Visual Studio Code', _onPath('code', pathFolders)),
      ('codium', 'VSCodium', _onPath('codium', pathFolders)),
      ('cursor', 'Cursor', _onPath('cursor', pathFolders)),
    ],
    _ => const <(String, String, List<String>)>[],
  };

  final results = <_App>[];
  for (final (id, label, candidates) in candidates) {
    for (final path in candidates) {
      final entity = Platform.isMacOS ? Directory(path) : File(path);
      if (!entity.isAbsolute || !await entity.exists()) continue;
      if (!windows &&
          !Platform.isMacOS &&
          (await entity.stat()).mode & 0x49 == 0) {
        continue;
      }
      results.add((id: id, label: label, path: path));
      break;
    }
  }
  return results;
}

Future<String> _xcodeTarget(String path) async {
  final entries =
      await Directory(path)
            .list(followLinks: false)
            .map((entry) => entry.path)
            .toList()
        ..sort();
  for (final suffix in ['.xcworkspace', '.xcodeproj', '/Package.swift']) {
    if (entries.where((entry) => entry.endsWith(suffix)).firstOrNull
        case final project?) {
      return project;
    }
  }
  throw const GitFailure(
    'This repository has no Xcode project, workspace, or Swift package at its root.',
  );
}

List<String> _macApplications(String name, Map<String, String> environment) => [
  '/Applications/$name',
  if (environment['HOME'] case final home?) '$home/Applications/$name',
];

List<String> _onPath(String name, List<String> folders) => [
  for (final folder in folders)
    if (Directory(folder.replaceAll('"', '')).isAbsolute)
      '${folder.replaceAll('"', '')}/$name',
];
