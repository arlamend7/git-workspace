enum GitIdentityKind { user, resource }

/// The provider's verified principal. The identifier is scoped to the
/// provider and instance on the surrounding GitAccount.
final class AuthenticatedIdentity {
  const AuthenticatedIdentity.user({
    required this.id,
    this.username,
    this.displayName,
    this.email,
    this.azureOrganizations = const [],
  }) : kind = GitIdentityKind.user;

  const AuthenticatedIdentity.resource({required this.id, this.displayName})
    : kind = GitIdentityKind.resource,
      username = null,
      email = null,
      azureOrganizations = const [];

  final GitIdentityKind kind;
  final String id;
  final String? username;
  final String? displayName;
  final String? email;
  final List<String> azureOrganizations;
}
