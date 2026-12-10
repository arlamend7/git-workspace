import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/data/integrations/setup_release_installer.dart';

final _digest = 'a' * 64;
const _tag = 'v3.0.2';

Map<String, Object> _asset(
  SetupInstallerTarget target,
  String name, {
  String authority = 'github.com',
}) => {
  'name': name,
  'browser_download_url':
      'https://$authority/${target.project}/releases/download/$_tag/$name',
  'digest': 'sha256:$_digest',
  'size': 1000,
};

void main() {
  const names = {
    SetupInstallerTarget.windowsX64: 'Git-2.54.0-64-bit.exe',
    SetupInstallerTarget.windowsArm64: 'Git-2.54.0-arm64.exe',
    SetupInstallerTarget.macosX64: 'gcm-osx-x64-3.0.2.pkg',
    SetupInstallerTarget.macosArm64: 'gcm-osx-arm64-3.0.2.pkg',
    SetupInstallerTarget.linuxX64: 'gcm-linux-x64-3.0.2.tar.gz',
    SetupInstallerTarget.linuxArm64: 'gcm-linux-arm64-3.0.2.tar.gz',
  };

  for (final entry in names.entries) {
    test('selects the official installer for ${entry.key.name}', () {
      final target = entry.key;
      final asset = selectSetupReleaseAsset({
        'tag_name': _tag,
        'draft': false,
        'prerelease': false,
        'assets': [
          _asset(target, entry.value, authority: 'example.com'),
          _asset(target, entry.value)..remove('digest'),
          for (final other in names.values.where((name) => name != entry.value))
            _asset(target, other),
          _asset(target, entry.value),
        ],
      }, target);
      expect(asset.name, entry.value);
      expect(asset.digest, _digest);
      expect(asset.url.authority, 'github.com');
    });
  }
}
