import 'package:material_ui/material_ui.dart';

import '../../../../domains/accounts/contracts/hosted_account_access.dart';
import '../../../../domains/accounts/models/git_account.dart';

class AccountConnectionDialog extends StatefulWidget {
  const AccountConnectionDialog({
    required this.account,
    required this.access,
    this.reauthenticate = false,
    this.onVerified,
    super.key,
  });

  final GitAccount account;
  final HostedAccountAccess access;
  final bool reauthenticate;
  final VoidCallback? onVerified;

  @override
  State<AccountConnectionDialog> createState() =>
      _AccountConnectionDialogState();
}

class _AccountConnectionDialogState extends State<AccountConnectionDialog> {
  late final _replaceToken =
      widget.reauthenticate && widget.account.usesAccessToken;
  late final _supported =
      widget.access.supports(widget.account) &&
      (!widget.reauthenticate ||
          (_replaceToken
              ? widget.access is ManagedTokenAccess
              : widget.access.canStartSignIn(widget.account)));
  late final _token = TextEditingController();
  Future<void>? _check;

  @override
  void initState() {
    super.initState();
    if (_supported && !_replaceToken) _check = _authenticate();
  }

  @override
  void dispose() {
    if (_replaceToken) _token.dispose();
    super.dispose();
  }

  Future<void> _authenticate() async {
    if (_replaceToken) {
      await (widget.access as ManagedTokenAccess).storeToken(
        widget.account,
        _token.text.trim(),
      );
    } else if (widget.reauthenticate) {
      await widget.access.signIn(widget.account);
    } else {
      await widget.access.verify(widget.account);
    }
    widget.onVerified?.call();
  }

  void _start() {
    final check = _authenticate();
    setState(() {
      _check = check;
    });
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: _check,
    builder: (context, snapshot) {
      final checking =
          _check != null && snapshot.connectionState != ConnectionState.done;
      final connected = _check != null && !checking && !snapshot.hasError;
      final message = switch (snapshot.error) {
        HostedAccountFailure(:final message) => message,
        _ => 'Could not verify the saved credential. Try again.',
      };
      final title = widget.reauthenticate
          ? 'Reauthenticate'
          : 'Test connection';
      return AlertDialog(
        title: Text('$title · ${widget.account.label}'),
        scrollable: true,
        content: Semantics(
          liveRegion: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              if (!_supported)
                const Text(
                  'This action is unavailable for this provider or authentication method.',
                )
              else if (connected)
                Text(
                  widget.account.usesSsh && widget.account.repositoryUrl == null
                      ? 'SSH host verified.'
                      : widget.account.requiresRepository
                      ? 'Repository reachable using system Git.'
                      : 'Connected as ${widget.account.username}@${widget.account.host}.',
                )
              else ...[
                if (_replaceToken)
                  TextField(
                    controller: _token,
                    enabled: !checking,
                    obscureText: true,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: const InputDecoration(
                      labelText: 'New personal access token',
                    ),
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (value) {
                      if (!checking && value.trim().isNotEmpty) _start();
                    },
                  ),
                if (checking) ...[
                  if (widget.reauthenticate && !_replaceToken)
                    const Text('Complete sign-in in your browser.'),
                  const LinearProgressIndicator(
                    semanticsLabel: 'Verifying account',
                  ),
                ] else if (snapshot.hasError)
                  Text(message),
              ],
            ],
          ),
        ),
        actions: [
          if (_supported && _replaceToken && !connected)
            FilledButton(
              onPressed: checking || _token.text.trim().isEmpty ? null : _start,
              child: const Text('Update token'),
            )
          else if (snapshot.hasError && !checking)
            OutlinedButton(onPressed: _start, child: const Text('Try again')),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      );
    },
  );
}
