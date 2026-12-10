import 'package:flutter/foundation.dart';

import '../models/git_account.dart';

typedef CredentialRemote = ({String path, String name, String url});

abstract interface class AccountRepository implements Listenable {
  List<GitAccount> get all;
  GitAccount? find(String id);
  GitAccount? defaultForHost(String host);
  String? assignedAccountId(CredentialRemote remote);
  Future<void> assignAccount(CredentialRemote remote, String? accountId);
  Future<void> save(GitAccount account, {bool? asDefault});
  Future<void> remove(String id);
}

extension RemoteAccountResolution on AccountRepository {
  GitAccount? accountForRemote(CredentialRemote remote) {
    if (!GitAccount.isGitHubHttpsRemote(remote.url)) return null;
    final assigned = assignedAccountId(remote);
    final account = assigned == null
        ? defaultForHost('github.com')
        : find(assigned);
    return account != null &&
            account.usesGitHubHttps &&
            account.hasValidGitHubUsername
        ? account
        : null;
  }
}
