import 'dart:ffi';
import 'dart:io';

String get runtimePlatform {
  final operatingSystem = switch (Platform.operatingSystem) {
    'macos' => 'macOS',
    'windows' => 'Windows',
    'linux' => 'Linux',
    final other => other,
  };
  final architecture = Abi.current().toString().split('_').last;
  return '$operatingSystem ($architecture)';
}
