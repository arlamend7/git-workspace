import 'dart:convert';
import 'dart:io';

const _timeout = Duration(seconds: 15);

Future<String?> latestStableWorkspaceRelease() async {
  final client = HttpClient()..connectionTimeout = _timeout;
  try {
    final request = await client
        .getUrl(
          Uri.https(
            'api.github.com',
            '/repos/arlamend7/git-workspace/releases/latest',
          ),
        )
        .timeout(_timeout);
    request.followRedirects = false;
    request.headers.set(
      HttpHeaders.acceptHeader,
      'application/vnd.github+json',
    );
    final response = await request.close().timeout(_timeout);
    if (response.statusCode == HttpStatus.notFound) return null;
    if (response.statusCode != HttpStatus.ok) {
      throw const HttpException('Release lookup failed.');
    }
    final body = await utf8.decoder.bind(response).join().timeout(_timeout);
    final release = jsonDecode(body);
    return release is Map<String, dynamic>
        ? release['tag_name'] as String?
        : null;
  } finally {
    client.close(force: true);
  }
}

Future<void> openWorkspaceSupportLink(Uri uri) async {
  final github =
      uri.authority == 'github.com' &&
      const {
        '/arlamend7/git-workspace/',
        '/arlamend7/git-workspace/tree/main/docs',
        '/arlamend7/git-workspace/releases',
        '/arlamend7/git-workspace/issues',
      }.contains(uri.path);
  final website =
      uri.authority == 'arlamend7.github.io' && uri.path == '/git-workspace/';
  if (uri.scheme != 'https' ||
      (!github && !website) ||
      uri.hasQuery ||
      uri.hasFragment) {
    throw ArgumentError('Unsupported workspace URL.');
  }
  await openDesktopUrl(uri);
}

Future<void> openDesktopUrl(Uri uri) async {
  if (Platform.isMacOS) {
    final result = await Process.run('/usr/bin/open', [uri.toString()]);
    if (result.exitCode != 0) throw StateError('Could not open URL.');
    return;
  }
  await Process.start(Platform.isWindows ? 'explorer.exe' : 'xdg-open', [
    uri.toString(),
  ], mode: ProcessStartMode.detached);
}
