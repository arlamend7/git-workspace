import '../../accounts/contracts/account_repository.dart';
import '../../accounts/models/git_account.dart';
import '../models/catalog_repository.dart';
import '../models/checkout.dart';
import '../models/git_remote.dart';

enum CredentialRelationship {
  account,
  credential,
  system,
  unmanaged,
  authenticationRequired,
}

typedef CredentialFilter = ({
  CredentialRelationship relationship,
  String? accountId,
  String? credentialId,
});

class RepositoryCredentialFilter {
  const RepositoryCredentialFilter(this.accounts);

  final AccountRepository accounts;

  static CredentialFilter forAccount(String accountId) => (
    relationship: CredentialRelationship.account,
    accountId: accountId,
    credentialId: null,
  );

  static CredentialFilter forCredential(
    String accountId,
    String credentialId,
  ) => (
    relationship: CredentialRelationship.credential,
    accountId: accountId,
    credentialId: credentialId,
  );

  static CredentialFilter forRelationship(
    CredentialRelationship relationship,
  ) => (relationship: relationship, accountId: null, credentialId: null);

  Iterable<CredentialFilter> _activeProfile(GitAccount account) sync* {
    yield forAccount(account.id);
    // The existing resolver selects a legacy profile. It cannot identify
    // which secondary credential was used just from a catalog account ID.
    if (account.credentials.singleOrNull case final credential?
        when account.credentialMetadata.isEmpty) {
      yield forCredential(account.id, credential.id);
    }
  }

  Set<CredentialFilter> forCheckout(Checkout checkout) {
    final matches = <CredentialFilter>{};
    var managed = false;
    for (final remote in checkout.remotes) {
      final reference = (
        path: checkout.path,
        name: remote.name,
        url: remote.url,
      );
      final account = accounts.accountForRemote(reference);
      if (account != null) {
        matches.addAll(_activeProfile(account));
        managed = true;
        if (!account.usesSsh) continue;
      }
      if (accounts.assignedAccountId(reference) != null && account == null) {
        matches.add(
          forRelationship(CredentialRelationship.authenticationRequired),
        );
      } else if (identifyRemote(remote.url) != null) {
        matches.add(forRelationship(CredentialRelationship.system));
      }
    }
    if (!managed) {
      matches.add(forRelationship(CredentialRelationship.unmanaged));
    }
    return matches;
  }

  Set<CredentialFilter> forCatalog(CatalogRepository repository) => {
    for (final id in repository.accountIds)
      if (accounts.find(id) case final account?) ..._activeProfile(account),
  };
}
