import 'package:material_ui/material_ui.dart';

import '../../../../domains/accounts/contracts/hosted_account_access.dart';
import '../../../../domains/accounts/models/git_account.dart';

class AccountConnectionDialog extends StatefulWidget {
  const AccountConnectionDialog({
    required this.account,
    required this.access,
    super.key,
  });

  final GitAccount account;
  final HostedAccountAccess access;

  @override
  State<AccountConnectionDialog> createState() =>
      _AccountConnectionDialogState();
}

class _AccountConnectionDialogState extends State<AccountConnectionDialog> {
  late final _supported = widget.access.supports(widget.account);
  Future<void>? _check;

  @override
  void initState() {
    super.initState();
    if (_supported) _check = _verify();
  }

  Future<void> _verify() =>
      Future<void>.sync(() => widget.access.verify(widget.account));

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: _check,
    builder: (context, snapshot) {
      final checking =
          _supported && snapshot.connectionState != ConnectionState.done;
      final message = switch (snapshot.error) {
        HostedAccountFailure(:final message) => message,
        _ => 'Could not verify the saved credential. Try again.',
      };
      return AlertDialog(
        title: Text('Test connection · ${widget.account.label}'),
        content: Semantics(
          liveRegion: true,
          child: !_supported
              ? const Text(
                  'Connection testing is currently available for GitHub.com HTTPS accounts.',
                )
              : checking
              ? const LinearProgressIndicator(
                  semanticsLabel: 'Verifying account',
                )
              : snapshot.hasError
              ? Text(message)
              : Text(
                  'Connected as ${widget.account.username}@${widget.account.host}.',
                ),
        ),
        actions: [
          if (snapshot.hasError)
            OutlinedButton(
              onPressed: checking
                  ? null
                  : () {
                      final retry = _verify();
                      setState(() {
                        _check = retry;
                      });
                    },
              child: const Text('Try again'),
            ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      );
    },
  );
}
