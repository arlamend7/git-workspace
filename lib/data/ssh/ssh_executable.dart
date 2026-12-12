import 'dart:io';

Future<String?> locateSshTool(
  String tool,
  String gitExecutable,
  Map<String, String> environment, {
  String? override,
  String? preferredDirectory,
}) async {
  if (override != null && File(override).isAbsolute) {
    return await File(override).exists() ? override : null;
  }
  final command = override?.isNotEmpty == true
      ? override!
      : Platform.isWindows
      ? '$tool.exe'
      : tool;
  if (command.contains('/') || command.contains('\\')) return null;
  final gitFile = File(gitExecutable);
  final directories = [
    ?preferredDirectory,
    if (Platform.isWindows && gitFile.isAbsolute)
      '${gitFile.parent.parent.path}/usr/bin',
    ...(environment['PATH'] ?? '').split(Platform.isWindows ? ';' : ':'),
    if (environment['SYSTEMROOT'] case final root? when Platform.isWindows)
      '$root/System32/OpenSSH',
    if (Platform.isMacOS) '/opt/homebrew/bin',
    if (!Platform.isWindows) ...['/usr/local/bin', '/usr/bin', '/bin'],
  ];
  for (final raw in directories) {
    final path = raw.replaceAll('"', '');
    if (!Directory(path).isAbsolute) continue;
    final candidate = File('$path${Platform.pathSeparator}$command');
    if (await candidate.exists()) return candidate.path;
  }
  return null;
}
