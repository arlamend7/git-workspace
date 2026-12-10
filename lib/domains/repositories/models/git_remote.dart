class GitRemote {
  const GitRemote(this.name, this.url);
  final String name;
  final String url;
}

/// A repository's host and full namespace, independent of its Git transport.
typedef RemoteIdentity = ({String host, int? port, String path});

RemoteIdentity? identifyRemote(String url) {
  var uri = Uri.tryParse(url.trim());
  if (uri == null || !uri.hasAuthority) {
    final scp = RegExp(
      r'^(?:[^@/:]+@)?(\[[0-9a-fA-F:]+\]|[a-zA-Z0-9.-]+):([^/].*|/.+)$',
    ).firstMatch(url.trim());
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
  final host = uri.host.toLowerCase();
  var path = segments.join('/');
  if (host == 'github.com') path = path.toLowerCase();
  path = path.replaceFirst(RegExp(r'\.git$'), '');
  if (path.isEmpty || path.endsWith('/')) return null;
  final normalPort = switch (uri.scheme) {
    'http' => 80,
    'https' => 443,
    'ssh' => 22,
    'git' => 9418,
    _ => 0,
  };
  return (
    host: host,
    port: !uri.hasPort || uri.port == normalPort ? null : uri.port,
    path: path,
  );
}
