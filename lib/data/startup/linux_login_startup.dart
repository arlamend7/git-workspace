import 'dart:io';

import '../../domains/settings/login_startup.dart';

final class LinuxLoginStartup implements LoginStartup {
  const LinuxLoginStartup(this.entry, this.executable);

  static const entryName = 'net.devcom.gitWorkspace.desktop';
  static const _managed = 'X-GitWorkspace-Managed=true';

  static LinuxLoginStartup? forEnvironment(
    Map<String, String> environment,
    String executable,
  ) {
    final config = environment['XDG_CONFIG_HOME'];
    final home = environment['HOME'];
    final base = config != null && Directory(config).isAbsolute
        ? config
        : home != null && Directory(home).isAbsolute
        ? '$home/.config'
        : null;
    final appImage = environment['APPIMAGE'];
    final binary = appImage != null && File(appImage).isAbsolute
        ? appImage
        : executable;
    if (base == null ||
        !File(binary).isAbsolute ||
        binary.contains(RegExp(r'[\x00-\x1f]'))) {
      return null;
    }
    return LinuxLoginStartup(File('$base/autostart/$entryName'), binary);
  }

  final File entry;
  final String executable;

  static String _execValue(String path) {
    // Exec applies desktop-string escaping before command-line unquoting.
    final argument = path
        .replaceAllMapped(RegExp(r'[\\"$`]'), (match) => '\\${match[0]}')
        .replaceAll('%', '%%');
    return '"${argument.replaceAll('\\', '\\\\')}"';
  }

  String get _expectedExec => 'Exec=${_execValue(executable)}';

  Future<List<String>?> _existing() async {
    final type = await FileSystemEntity.type(entry.path, followLinks: false);
    if (type == FileSystemEntityType.notFound) return null;
    if (type != FileSystemEntityType.file || await entry.length() > 16 * 1024) {
      throw const FileSystemException('Invalid autostart entry.');
    }
    final lines = await entry.readAsLines();
    if (!lines.contains(_managed)) {
      throw const FileSystemException('Sign-in entry is managed elsewhere.');
    }
    return lines;
  }

  @override
  Future<LoginStartupStatus> status() async {
    try {
      final current = await _existing();
      final enabled =
          current != null &&
          current.contains(_expectedExec) &&
          !current.any((line) => line.trim() == 'Hidden=true');
      return enabled ? LoginStartupStatus.enabled : LoginStartupStatus.disabled;
    } on FileSystemException {
      return LoginStartupStatus.unavailable;
    }
  }

  @override
  Future<LoginStartupStatus> change(bool enabled) async {
    final current = await _existing();
    if (enabled) {
      if (!await File(executable).exists()) {
        throw const FileSystemException(
          'The application executable is unavailable.',
        );
      }
      await entry.parent.create(recursive: true);
      final directory = await entry.parent.createTemp('.git-workspace-login-');
      try {
        final next = File('${directory.path}/startup.desktop');
        await next.writeAsString(
          [
            '[Desktop Entry]',
            'Type=Application',
            'Name=Git Workspace',
            _expectedExec,
            'Terminal=false',
            _managed,
            '',
          ].join('\n'),
          flush: true,
        );
        await next.rename(entry.path);
      } finally {
        await directory.delete(recursive: true);
      }
    } else if (current != null) {
      await entry.delete();
    }
    return status();
  }
}
