import 'dart:io';

import '../../domains/repositories/contracts/repository_launcher.dart';
import '../../domains/repositories/models/git_failure.dart';

Future<void> launchRepository(String path, RepositoryTarget target) async {
  final directory = Directory(path);
  if (!directory.isAbsolute || !await directory.exists()) {
    throw const GitFailure('The repository folder is unavailable.');
  }

  final (executable, arguments) = switch ((Platform.operatingSystem, target)) {
    ('macos', RepositoryTarget.folder) => ('/usr/bin/open', [directory.path]),
    ('macos', RepositoryTarget.terminal) => (
      '/usr/bin/open',
      ['-a', 'Terminal', directory.path],
    ),
    ('macos', RepositoryTarget.editor) => (
      '/usr/bin/open',
      ['-a', 'Visual Studio Code', directory.path],
    ),
    ('windows', RepositoryTarget.folder) => ('explorer.exe', [directory.path]),
    ('windows', RepositoryTarget.terminal) => (
      'wt.exe',
      ['-d', directory.path],
    ),
    ('windows', RepositoryTarget.editor) => (_windowsCode(), [directory.path]),
    ('linux', RepositoryTarget.folder) => ('xdg-open', [directory.path]),
    ('linux', RepositoryTarget.terminal) => ('x-terminal-emulator', <String>[]),
    ('linux', RepositoryTarget.editor) => ('code', [directory.path]),
    _ => throw const GitFailure(
      'Desktop launch is unavailable on this platform.',
    ),
  };
  final failure = switch (target) {
    RepositoryTarget.folder => 'Could not open the system file manager.',
    RepositoryTarget.terminal => 'Could not open a supported terminal.',
    RepositoryTarget.editor => 'Could not open Visual Studio Code.',
  };
  try {
    if (Platform.isMacOS) {
      final result = await Process.run(executable, arguments);
      if (result.exitCode != 0) throw GitFailure(failure);
    } else {
      await Process.start(
        executable,
        arguments,
        workingDirectory: directory.path,
        mode: ProcessStartMode.detached,
      );
    }
  } on ProcessException {
    throw GitFailure(failure);
  }
}

String _windowsCode() {
  final env = Platform.environment;
  final locations = [
    if (env['LOCALAPPDATA'] case final value?)
      '$value\\Programs\\Microsoft VS Code\\Code.exe',
    if (env['ProgramFiles'] case final value?)
      '$value\\Microsoft VS Code\\Code.exe',
  ];
  return locations.firstWhere(
    (path) => File(path).existsSync(),
    orElse: () => 'Code.exe',
  );
}
