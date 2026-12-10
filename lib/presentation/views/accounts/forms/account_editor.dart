import 'package:material_ui/material_ui.dart';

import '../../../../domains/accounts/contracts/account_repository.dart';
import '../../../../domains/accounts/contracts/hosted_account_access.dart';
import '../../../../domains/accounts/models/git_account.dart';

import 'account_editor_state.dart';

class AccountEditor extends StatefulWidget {
  const AccountEditor({
    required this.accounts,
    this.account,
    this.hostedAccess,
    this.onSaved,
    super.key,
  });

  final AccountRepository accounts;
  final GitAccount? account;
  final HostedAccountAccess? hostedAccess;
  final VoidCallback? onSaved;

  @override
  State<AccountEditor> createState() => AccountEditorState();
}
