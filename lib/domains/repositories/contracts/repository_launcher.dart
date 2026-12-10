enum RepositoryTarget { folder, terminal, editor }

typedef RepositoryLauncher = Future<void> Function(
  String path,
  RepositoryTarget target,
);
