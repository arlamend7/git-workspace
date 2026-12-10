import 'package:flutter/foundation.dart';

import '../../domains/accounts/contracts/account_repository.dart';
import '../../domains/accounts/models/git_account.dart';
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
  Future<void> save(GitAccount account, {bool? asDefault}) => _store.change((
    data,
  ) {
    final items = (data['accounts'] as List<dynamic>?) ?? [];
    if (items.any(
      (item) =>
          item['id'] != account.id &&
          item['host'] == account.host &&
          item['username'].toString().toLowerCase() ==
              account.username.toLowerCase(),
    )) {
      throw StateError('An account already exists for this host and username.');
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
    if (defaults.isNotEmpty || data.containsKey('accountDefaults')) {
      data['accountDefaults'] = defaults;
    }
  });

  @override
  Future<void> remove(String id) => _store.change((data) {
    (data['accountDefaults'] as Map<String, dynamic>?)?.removeWhere(
      (_, value) => value == id,
    );
    (data['accounts'] as List<dynamic>?)?.removeWhere(
      (item) => item['id'] == id,
    );
  });

  static GitAccount _decode(Map<String, dynamic> json) => GitAccount(
    id: json['id'] as String,
    provider: json['provider'] as String,
    host: json['host'] as String,
    label: json['label'] as String,
    username: json['username'] as String,
    method: json['method'] as String,
  );

  static Map<String, dynamic> _encode(GitAccount account) => {
    'id': account.id,
    'provider': account.provider,
    'host': account.host,
    'label': account.label,
    'username': account.username,
    'method': account.method,
  };
}
