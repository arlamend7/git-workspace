import '../../repositories/models/catalog_repository.dart';
import '../models/git_account.dart';

abstract interface class HostedAccountAccess {
  bool supports(GitAccount account);

  Future<void> signIn(GitAccount account);

  Future<void> verify(GitAccount account);

  Future<({List<CatalogRepository> repositories, bool restricted})>
  listRepositories(GitAccount account);
}

/// Optional capabilities for profiles tested against a specific repository.
abstract interface class RepositoryAccountConnection {
  bool canSignIn(GitAccount account);
}

extension AccountSignInSupport on HostedAccountAccess {
  bool canStartSignIn(GitAccount account) => switch (this) {
    final RepositoryAccountConnection access => access.canSignIn(account),
    _ => supports(account) && !account.usesSsh,
  };
}

abstract interface class ManagedTokenAccess {
  Future<void> storeToken(GitAccount account, String token);
  Future<void> removeToken(GitAccount account);
}

class HostedAccountFailure implements Exception {
  const HostedAccountFailure(this.message);
  final String message;
}
