import 'package:flutter/foundation.dart';

import '../models/git_account.dart';

abstract interface class AccountRepository implements Listenable {
  List<GitAccount> get all;
  GitAccount? find(String id);
  GitAccount? defaultForHost(String host);
  Future<void> save(GitAccount account, {bool? asDefault});
  Future<void> remove(String id);
}
