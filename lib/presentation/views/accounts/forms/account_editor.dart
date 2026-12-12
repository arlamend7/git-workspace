import 'package:material_ui/material_ui.dart';

import '../../../../domains/accounts/contracts/account_repository.dart';
import '../../../../domains/accounts/contracts/hosted_account_access.dart';
import '../../../../domains/accounts/models/git_account.dart';

import '../../../../features/settings/folders_section.dart';
import 'account_editor_state.dart';

class AccountEditor extends StatefulWidget {
  const AccountEditor({
    required this.accounts,
    this.account,
    this.hostedAccess,
    this.onSaved,
    this.chooseKeyFile,
    super.key,
  });

  final AccountRepository accounts;
  final GitAccount? account;
  final HostedAccountAccess? hostedAccess;
  final VoidCallback? onSaved;

  /// Opens a native file picker for an existing SSH private key.
  final ChooseFile? chooseKeyFile;

  @override
  State<AccountEditor> createState() => AccountEditorState();
}
