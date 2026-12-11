enum RepositoryTarget { folder, terminal, editor }

typedef RepositoryLauncher = Future<void> Function(
  String path,
  RepositoryTarget target,
);

typedef RepositoryApp = ({String id, String label});
typedef InstalledRepositoryApps = Future<List<RepositoryApp>> Function(
  RepositoryTarget target,
);
