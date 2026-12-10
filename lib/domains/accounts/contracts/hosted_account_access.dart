import '../../repositories/models/catalog_repository.dart';
import '../models/git_account.dart';

abstract interface class HostedAccountAccess {
  bool supports(GitAccount account);

  Future<void> signIn(GitAccount account);

  Future<void> verify(GitAccount account);

  Future<({List<CatalogRepository> repositories, bool restricted})>
  listRepositories(GitAccount account);
}

class HostedAccountFailure implements Exception {
  const HostedAccountFailure(this.message);
  final String message;
}
