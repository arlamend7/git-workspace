import 'package:flutter/foundation.dart';

import '../../domains/accounts/contracts/account_repository.dart';
import '../../domains/accounts/models/authenticated_identity.dart';
import '../../domains/accounts/models/git_account.dart';
import '../../domains/accounts/models/git_credential.dart';
import '../../domains/storage/services/workspace_store.dart';

final class WorkspaceAccountRepository implements AccountRepository {
  WorkspaceAccountRepository(this._store);
  final WorkspaceStore _store;

  @override
  void addListener(VoidCallback listener) => _store.addListener(listener);

  @override
  void removeListener(VoidCallback listener) => _store.removeListener(listener);

  @override
  List<GitAccount> get all => [
    for (final item in _store.get<List<dynamic>>('accounts') ?? [])
      _decode(item as Map<String, dynamic>),
  ];

  @override
  GitAccount? find(String id) {
    for (final account in all) {
      if (account.id == id) return account;
    }
    return null;
  }

  @override
  GitAccount? defaultForHost(String host) {
    final id = _store.get<Map<String, dynamic>>(
      'accountDefaults',
    )?[host.toLowerCase()];
    if (id is! String) return null;
    final account = find(id);
    return account?.host.toLowerCase() == host.toLowerCase() ? account : null;
  }

  @override
  String? assignedAccountId(CredentialRemote remote) {
    final bindings = _store.get<List<dynamic>>('remoteAccounts') ?? [];
    for (final item in bindings) {
      if (item['path'] == remote.path &&
          item['remote'] == remote.name &&
          item['url'] == remote.url) {
        return item['accountId'] as String;
      }
    }
    return null;
  }

  @override
  Future<void> assignAccount(CredentialRemote remote, String? accountId) =>
      _store.change((data) {
        final items = (data['accounts'] as List<dynamic>?) ?? [];
        if (accountId != null &&
            !items
                .map((item) => _decode(item as Map<String, dynamic>))
                .any(
                  (item) =>
                      item.id == accountId && item.matchesGitRemote(remote.url),
                )) {
          throw StateError(
            'Choose a saved account compatible with this remote.',
          );
        }
        final bindings = (data['remoteAccounts'] as List<dynamic>?) ?? [];
        bindings.removeWhere(
          (item) =>
              item['path'] == remote.path && item['remote'] == remote.name,
        );
        if (accountId != null) {
          bindings.add({
            'path': remote.path,
            'remote': remote.name,
            'url': remote.url,
            'accountId': accountId,
          });
        }
        data['remoteAccounts'] = bindings;
      });

  @override
  Future<void> save(GitAccount account, {bool? asDefault}) => _store.change((
    data,
  ) {
    final items = (data['accounts'] as List<dynamic>?) ?? [];
    if (items.any((item) {
      final existing = _decode(item as Map<String, dynamic>);
      if (existing.id == account.id ||
          existing.provider != account.provider ||
          existing.baseUri != account.baseUri ||
          existing.host.toLowerCase() != account.host.toLowerCase()) {
        return false;
      }
      final existingIdentity = existing.identity;
      final identity = account.identity;
      if (existingIdentity != null && identity != null) {
        return existingIdentity.kind == identity.kind &&
            existingIdentity.id == identity.id;
      }
      if (existingIdentity?.kind == GitIdentityKind.resource ||
          identity?.kind == GitIdentityKind.resource) {
        return false;
      }
      return account.username.isNotEmpty &&
          existing.username.toLowerCase() == account.username.toLowerCase();
    })) {
      throw StateError(
        'An account already exists for this provider and identity.',
      );
    }
    final index = items.indexWhere((item) => item['id'] == account.id);
    if (index == -1) {
      items.add(_encode(account));
    } else {
      items[index] = _encode(account);
    }
    data['accounts'] = items;
    final defaults = (data['accountDefaults'] as Map<String, dynamic>?) ?? {};
    final host = account.host.toLowerCase();
    defaults.removeWhere(
      (key, value) =>
          value == account.id && (key != host || asDefault == false),
    );
    if (asDefault == true) defaults[host] = account.id;
    (data['remoteAccounts'] as List<dynamic>?)?.removeWhere(
      (item) =>
          item['accountId'] == account.id &&
          !account.matchesGitRemote(item['url'] as String),
    );
    if (defaults.isNotEmpty || data.containsKey('accountDefaults')) {
      data['accountDefaults'] = defaults;
    }
  });

  @override
  Future<void> remove(String id) => _store.change((data) {
    (data['remoteAccounts'] as List<dynamic>?)?.removeWhere(
      (item) => item['accountId'] == id,
    );
    (data['accountDefaults'] as Map<String, dynamic>?)?.removeWhere(
      (_, value) => value == id,
    );
    (data['accounts'] as List<dynamic>?)?.removeWhere(
      (item) => item['id'] == id,
    );
  });

  // A catalog request may finish after an account was edited or removed.
  // Update only the verified memberships, never the profile or its default.
  Future<void> refreshAzureMemberships(
    GitAccount account,
    List<String> names,
  ) async {
    if (!account.discoversAzureOrganizations ||
        listEquals(account.identity?.azureOrganizations, names)) {
      return;
    }
    await _store.change((data) {
      for (final row in data['accounts'] as List? ?? const []) {
        if (row['id'] != account.id) continue;
        final current = _decode(row);
        if (current.storageId == account.storageId &&
            current.identity != null &&
            current.identity!.id == account.identity?.id) {
          row['identity']['azureOrganizations'] = names;
        }
      }
    });
  }

  static GitAccount _decode(Map<String, dynamic> json) => GitAccount(
    id: json['id'] as String,
    provider: json['provider'] as String,
    host: json['host'] as String,
    label: json['label'] as String,
    username: json['username'] as String,
    method: json['method'] as String,
    repositoryUrl: json['repositoryUrl'] as String?,
    instanceUrl: json['instanceUrl'] as String?,
    identity: switch (json['identity']) {
      final Map<String, dynamic> identity => _decodeIdentity(identity),
      _ => null,
    },
    credentialMetadata: List.unmodifiable([
      for (final item in json['credentials'] as List<dynamic>? ?? [])
        _decodeCredential(item as Map<String, dynamic>),
    ]),
  );

  static Map<String, dynamic> _encode(GitAccount account) => {
    'id': account.id,
    'provider': account.provider,
    'host': account.host,
    'label': account.legacyLabel,
    'username': account.username,
    'method': account.method,
    'repositoryUrl': ?account.repositoryUrl,
    'instanceUrl': ?account.instanceUrl,
    if (account.identity case final identity?)
      'identity': {
        'kind': identity.kind.name,
        'id': identity.id,
        'username': ?identity.username,
        'displayName': ?identity.displayName,
        'email': ?identity.email,
        if (identity.azureOrganizations.isNotEmpty)
          'azureOrganizations': identity.azureOrganizations,
      },
    if (account.credentialMetadata.isNotEmpty)
      'credentials': [
        for (final credential in account.credentialMetadata)
          {
            'id': credential.id,
            'method': credential.method.name,
            'transport': ?credential.transport?.name,
            'reference': ?credential.reference,
            'sshUsername': ?credential.sshUsername,
            'fingerprint': ?credential.fingerprint,
          },
      ],
  };

  static AuthenticatedIdentity _decodeIdentity(Map<String, dynamic> json) {
    final id = json['id'] as String;
    final displayName = json['displayName'] as String?;
    return switch (GitIdentityKind.values.byName(json['kind'] as String)) {
      GitIdentityKind.resource => AuthenticatedIdentity.resource(
        id: id,
        displayName: displayName,
      ),
      GitIdentityKind.user => AuthenticatedIdentity.user(
        id: id,
        displayName: displayName,
        username: json['username'] as String?,
        email: json['email'] as String?,
        azureOrganizations: List<String>.unmodifiable(
          json['azureOrganizations'] as List? ?? const [],
        ),
      ),
    };
  }

  static GitCredential _decodeCredential(Map<String, dynamic> json) =>
      GitCredential(
        id: json['id'] as String,
        method: GitAuthenticationMethod.values.byName(json['method'] as String),
        transport: switch (json['transport']) {
          final String transport => GitTransport.values.byName(transport),
          _ => null,
        },
        reference: json['reference'] as String?,
        sshUsername: json['sshUsername'] as String?,
        fingerprint: json['fingerprint'] as String?,
      );
}
