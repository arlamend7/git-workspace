import '../../domains/storage/services/workspace_store.dart';

class GitAccount {
  const GitAccount({
    required this.id,
    required this.provider,
    required this.host,
    required this.label,
    required this.username,
    required this.method,
  });

  factory GitAccount.fromJson(Map<String, dynamic> json) => GitAccount(
    id: json['id'] as String,
    provider: json['provider'] as String,
    host: json['host'] as String,
    label: json['label'] as String,
    username: json['username'] as String,
    method: json['method'] as String,
  );

  final String id;
  final String provider;
  final String host;
  final String label;
  final String username;
  final String method;

  Map<String, dynamic> toJson() => {
    'id': id,
    'provider': provider,
    'host': host,
    'label': label,
    'username': username,
    'method': method,
  };
}

class Accounts {
  Accounts(this.store);
  final WorkspaceStore store;

  List<GitAccount> get all => [
    for (final item in store.get<List<dynamic>>('accounts') ?? [])
      GitAccount.fromJson(item as Map<String, dynamic>),
  ];

  GitAccount? find(String id) {
    for (final account in all) {
      if (account.id == id) return account;
    }
    return null;
  }

  Future<void> save(GitAccount account) => store.change((data) {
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
      items.add(account.toJson());
    } else {
      items[index] = account.toJson();
    }
    data['accounts'] = items;
  });
}
