class GitRemote {
  const GitRemote(this.name, this.url);
  final String name;
  final String url;
}

/// A repository's host and full namespace, independent of its Git transport.
typedef RemoteIdentity = ({String host, int? port, String path});

RemoteIdentity? identifyRemote(String url) {
  final value = url.trim();
  if (RegExp(r'^[A-Za-z]:[/\\]|[\x00-\x1f\x7f]').hasMatch(value)) return null;
  var uri = Uri.tryParse(value);
  if (uri == null || !uri.hasAuthority) {
    if (value.contains('://')) return null;
    final scp = RegExp(
      r'^(?:[^@/:]+@)?(\[[0-9a-fA-F:]+\]|[a-zA-Z0-9.-]+):([^/].*|/.+)$',
    ).firstMatch(value);
    if (scp == null) return null;
    uri = Uri.tryParse(
      'ssh://${scp[1]}/${scp[2]!.replaceFirst(RegExp(r'^/+'), '')}',
    );
  }
  if (uri == null ||
      !const {'http', 'https', 'ssh', 'git'}.contains(uri.scheme) ||
      uri.host.isEmpty ||
      uri.userInfo.contains(':') ||
      uri.hasQuery ||
      uri.hasFragment) {
    return null;
  }
  final segments = uri.pathSegments
      .where((segment) => segment.isNotEmpty)
      .toList();
  if (segments.isEmpty ||
      segments.any(
        (part) =>
            part == '.' ||
            part == '..' ||
            part.contains('/') ||
            part.contains('\\'),
      )) {
    return null;
  }
  var host = uri.host.toLowerCase();
  var path = segments.join('/');
  final normalPort = switch (uri.scheme) {
    'http' => 80,
    'https' => 443,
    'ssh' => 22,
    'git' => 9418,
    _ => 0,
  };
  var port = !uri.hasPort || uri.port == normalPort ? null : uri.port;
  if (host == 'ssh.github.com' && uri.scheme == 'ssh' && port == 443) {
    host = 'github.com';
    port = null;
  }
  if (host == 'github.com') path = path.toLowerCase();

  final azureSsh =
      host == 'ssh.dev.azure.com' &&
      uri.scheme == 'ssh' &&
      port == null &&
      segments.length == 4 &&
      segments.first == 'v3';
  if (azureSsh) {
    host = 'dev.azure.com';
    path = '${segments[1]}/${segments[2]}/_git/${segments[3]}';
  }
  final azureHttps =
      host == 'dev.azure.com' &&
      (uri.scheme == 'https' || azureSsh) &&
      port == null &&
      segments.length == 4 &&
      (azureSsh || segments[2] == '_git');
  if (!azureHttps) path = path.replaceFirst(RegExp(r'\.git$'), '');
  if (path.isEmpty || path.endsWith('/')) return null;
  return (host: host, port: port, path: path);
}
