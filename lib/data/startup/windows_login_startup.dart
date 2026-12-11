import 'dart:io';

import '../../domains/settings/login_startup.dart';

typedef WindowsStartupCommand = Future<String> Function(
  String action,
  String commandLine,
);

final class WindowsLoginStartup implements LoginStartup {
  const WindowsLoginStartup(this.executable, {WindowsStartupCommand? run})
    : _run = run ?? _registry;

  final String executable;
  final WindowsStartupCommand _run;

  String get _commandLine => '"$executable"';
  bool get _valid =>
      _commandLine.length <= 260 &&
      !executable.contains(RegExp(r'["\x00-\x1f]'));

  @override
  Future<LoginStartupStatus> status() => _invoke('status');

  @override
  Future<LoginStartupStatus> change(bool enabled) =>
      _invoke(enabled ? 'enable' : 'disable');

  Future<LoginStartupStatus> _invoke(String action) async {
    if (!_valid) return LoginStartupStatus.unsupported;
    return switch (await _run(action, _commandLine)) {
      'enabled' => LoginStartupStatus.enabled,
      'disabled' => LoginStartupStatus.disabled,
      _ => LoginStartupStatus.unavailable,
    };
  }

  static Future<String> _registry(String action, String commandLine) async {
    final root = Platform.environment['SystemRoot'];
    if (root == null) return 'unavailable';
    final executable = '$root/System32/WindowsPowerShell/v1.0/powershell.exe';
    if (!File(executable).isAbsolute) return 'unavailable';

    final process = await Process.run(
      executable,
      [
        '-NoLogo',
        '-NoProfile',
        '-NonInteractive',
        '-Command',
        r'''
$ErrorActionPreference = 'Stop'
$path = 'Software\Microsoft\Windows\CurrentVersion\Run'
$name = 'net.devcom.gitWorkspace'
$base = [Microsoft.Win32.Registry]::CurrentUser
$operation = $env:GIT_WORKSPACE_STARTUP_ACTION
$command = $env:GIT_WORKSPACE_STARTUP_COMMAND
$key = $null
try {
  if ($operation -eq 'enable') {
    $key = $base.CreateSubKey($path)
    $key.SetValue($name, $command, [Microsoft.Win32.RegistryValueKind]::String)
  } elseif ($operation -eq 'disable') {
    $key = $base.OpenSubKey($path, $true)
    if ($null -ne $key) { $key.DeleteValue($name, $false) }
  } else {
    $key = $base.OpenSubKey($path)
  }
  if ($null -ne $key -and $key.GetValue($name) -ceq $command) { 'enabled' }
  else { 'disabled' }
} finally {
  if ($null -ne $key) { $key.Dispose() }
}
''',
      ],
      environment: {
        'GIT_WORKSPACE_STARTUP_ACTION': action,
        'GIT_WORKSPACE_STARTUP_COMMAND': commandLine,
      },
    );
    if (process.exitCode != 0) {
      throw const FileSystemException(
        'Could not update Windows startup registration.',
      );
    }
    return (process.stdout as String).trim();
  }
}
