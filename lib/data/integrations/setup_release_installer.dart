import 'dart:convert';
import 'dart:io';

const gitWindowsProject = 'git-for-windows/git';
const credentialManagerProject = 'git-ecosystem/git-credential-manager';

enum SetupInstallerTarget {
  windowsX64(gitWindowsProject, r'^Git-[0-9][0-9.]*-64-bit\.exe$'),
  windowsArm64(gitWindowsProject, r'^Git-[0-9][0-9.]*-arm64\.exe$'),
  macosX64(credentialManagerProject, r'^gcm-osx-x64-[0-9][0-9.]*\.pkg$'),
  macosArm64(credentialManagerProject, r'^gcm-osx-arm64-[0-9][0-9.]*\.pkg$'),
  linuxX64(credentialManagerProject, r'^gcm-linux-x64-[0-9][0-9.]*\.tar\.gz$'),
  linuxArm64(
    credentialManagerProject,
    r'^gcm-linux-arm64-[0-9][0-9.]*\.tar\.gz$',
  );

  const SetupInstallerTarget(this.project, this.pattern);
  final String project;
  final String pattern;
}

typedef SetupReleaseAsset = ({Uri url, String digest, String name, int size});

SetupReleaseAsset selectSetupReleaseAsset(
  Object? release,
  SetupInstallerTarget target,
) {
  final filename = RegExp(target.pattern);
  if (release case {
    'tag_name': final String tag,
    'draft': false,
    'prerelease': false,
    'assets': final List<dynamic> assets,
  }) {
    for (final item in assets) {
      if (item
          case {
            'name': final String name,
            'browser_download_url': final String url,
            'digest': final String digest,
            'size': final int size,
          }
          when filename.hasMatch(name) &&
              RegExp(r'^sha256:[a-f0-9]{64}$').hasMatch(digest) &&
              size > 0 &&
              size < 200 * 1024 * 1024) {
        final expected = Uri.https(
          'github.com',
          '/${target.project}/releases/download/$tag/$name',
        );
        if (url == expected.toString()) {
          return (
            url: expected,
            digest: digest.substring(7),
            name: name,
            size: size,
          );
        }
      }
    }
  }
  throw StateError('No verified installer is available for this platform.');
}

Future<void> withSetupReleaseInstaller(
  SetupInstallerTarget target,
  Future<void> Function(File file) install,
) async {
  final directory = await Directory.systemTemp.createTemp(
    'git-workspace-setup-',
  );
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    final response = await _get(
      client,
      Uri.https('api.github.com', '/repos/${target.project}/releases/latest'),
    );
    final release = jsonDecode(
      await utf8.decoder
          .bind(response)
          .timeout(const Duration(seconds: 30))
          .join(),
    );
    final asset = selectSetupReleaseAsset(release, target);
    final file = File('${directory.path}/${asset.name}');
    final download = await _get(client, asset.url, allowDownloadRedirect: true);
    var written = 0;
    final sink = file.openWrite();
    try {
      await for (final chunk in download.timeout(const Duration(seconds: 30))) {
        written += chunk.length;
        if (written > asset.size) throw StateError('Installer size changed.');
        sink.add(chunk);
      }
    } finally {
      await sink.close();
    }
    if (written != asset.size) {
      throw StateError('The installer download was incomplete. Try again.');
    }
    if (!await setupInstallerMatchesDigest(file, asset.digest)) {
      throw StateError('The installer failed its SHA-256 check.');
    }
    await install(file);
  } finally {
    client.close(force: true);
    try {
      await directory.delete(recursive: true);
    } on FileSystemException {
      // A native installer can briefly retain the file after exiting.
    }
  }
}

Future<HttpClientResponse> _get(
  HttpClient client,
  Uri uri, {
  bool allowDownloadRedirect = false,
}) async {
  for (var redirects = 0; redirects < 4; redirects++) {
    final request = await client
        .getUrl(uri)
        .timeout(const Duration(seconds: 15));
    request.followRedirects = false;
    request.headers.set(HttpHeaders.userAgentHeader, 'Git-Workspace-Setup');
    final response = await request.close().timeout(const Duration(seconds: 30));
    if (response.statusCode == HttpStatus.ok) return response;
    final location = response.headers.value(HttpHeaders.locationHeader);
    final redirect = response.isRedirect ? Uri.tryParse(location ?? '') : null;
    if (!allowDownloadRedirect ||
        redirect == null ||
        redirect.scheme != 'https' ||
        redirect.authority != 'release-assets.githubusercontent.com') {
      break;
    }
    await response.drain<void>().timeout(const Duration(seconds: 15));
    uri = redirect;
  }
  throw StateError('Could not download the official installer.');
}

Future<bool> setupInstallerMatchesDigest(File file, String expected) async {
  final systemRoot = Platform.environment['SystemRoot'] ?? r'C:\Windows';
  final (command, args) = switch (Platform.operatingSystem) {
    'windows' => (
      '$systemRoot/System32/certutil.exe',
      ['-hashfile', file.path, 'SHA256'],
    ),
    'macos' => ('/usr/bin/shasum', ['-a', '256', file.path]),
    _ => ('/usr/bin/sha256sum', [file.path]),
  };
  final result = await Process.run(command, args);
  return result.exitCode == 0 &&
      (result.stdout as String)
          .toLowerCase()
          .split(RegExp(r'\s+'))
          .contains(expected.toLowerCase());
}
