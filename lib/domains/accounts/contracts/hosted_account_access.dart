import '../../repositories/models/catalog_repository.dart';
import '../models/authenticated_identity.dart';
import '../models/git_account.dart';
import '../models/ssh_identity.dart';

abstract interface class HostedAccountAccess {
  bool supports(GitAccount account);

  Future<void> signIn(GitAccount account);

  Future<void> verify(GitAccount account);

  Future<({List<CatalogRepository> repositories, bool restricted})>
  listRepositories(GitAccount account);
}

/// A provider API can list repositories without probing individual remotes.
abstract interface class HostedCatalogEligibility {
  bool supportsHostedCatalog(GitAccount account);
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

/// Account adapters can return a principal when the provider verifies it.
abstract interface class AccountIdentityAccess {
  Future<AuthenticatedIdentity?> authenticateIdentity(
    GitAccount account, {
    required bool interactive,
  });

  Future<AuthenticatedIdentity?> storeTokenAndIdentify(
    GitAccount account,
    String token,
  );
}

abstract interface class SshIdentityAccess {
  Future<List<SshIdentity>> discoverSshIdentities();

  /// Reads public metadata for a private key file. The matching `.pub` file
  /// must exist; the private key itself is never read beyond its header.
  Future<SshIdentity> inspectSshKey(String privateKeyPath);

  /// Creates a new key pair in the user's SSH folder without a passphrase and
  /// never overwrites an existing file.
  Future<SshIdentity> generateSshKey({
    required String fileName,
    required String comment,
    bool rsa = false,
  });

  /// The one-line public key to paste into a provider's SSH key settings.
  Future<String> readSshPublicKey(String privateKeyPath);
}

abstract interface class ManagedTokenAccess {
  Future<void> storeToken(GitAccount account, String token);
  Future<void> removeToken(GitAccount account);
}

class HostedAccountFailure implements Exception {
  const HostedAccountFailure(this.message, {this.retryAfter});
  final String message;
  final DateTime? retryAfter;
}

abstract interface class BrowserCapabilities {
  Future<bool> hasCredentialManager();
  bool offersBrowser(GitAccount account);
  Future<void> openTokenSettings(GitAccount account);
  bool get canDiscoverOrganizations;
  Future<List<String>> organizations(String id);
  void discardPending(String id);
}
