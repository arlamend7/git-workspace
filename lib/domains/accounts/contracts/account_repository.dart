import '../../repositories/models/clone_request.dart';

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
  GitAccount? defaultForRemoteUrl(String url) {
    final host = CloneRequest.remoteHost(url);
    if (host == null) return null;
    final direct = defaultForHost(host);
    if (direct?.matchesGitRemote(url) == true) return direct;
    for (final account in all) {
      if (account.host != host &&
          defaultForHost(account.host)?.id == account.id &&
          account.matchesGitRemote(url)) {
        return account;
      }
    }
    return null;
  }

  GitAccount? accountForRemote(CredentialRemote remote) {
    final assigned = assignedAccountId(remote);
    if (assigned == null) return defaultForRemoteUrl(remote.url);
    final account = find(assigned);
    return account?.matchesGitRemote(remote.url) == true ? account : null;
  }
}
