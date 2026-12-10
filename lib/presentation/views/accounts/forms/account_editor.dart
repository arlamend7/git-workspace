import 'package:material_ui/material_ui.dart';

import '../../../../domains/accounts/contracts/account_repository.dart';
import '../../../../domains/accounts/models/git_account.dart';

import 'account_editor_state.dart';

class AccountEditor extends StatefulWidget {
  const AccountEditor({required this.accounts, this.account, super.key});

  final AccountRepository accounts;
  final GitAccount? account;

  @override
  State<AccountEditor> createState() => AccountEditorState();
}
