import 'package:flutter/foundation.dart';

import '../models/git_account.dart';

abstract interface class AccountRepository implements Listenable {
  List<GitAccount> get all;
  GitAccount? find(String id);
  Future<void> save(GitAccount account);
  Future<void> remove(String id);
}
