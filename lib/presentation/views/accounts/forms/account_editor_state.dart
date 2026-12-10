import 'package:material_ui/material_ui.dart';

import '../../../../domains/accounts/contracts/hosted_account_access.dart';
import '../../../../domains/accounts/models/git_account.dart';
import '../../../../shared/themes/workspace_theme.dart';
import '../../../../shared/widgets/workspace_dropdown.dart';
import 'account_editor.dart';

class AccountEditorState extends State<AccountEditor> {
  final _form = GlobalKey<FormState>();
  late final _host = TextEditingController(
    text: widget.account?.host ?? 'github.com',
  );
  late final _label = TextEditingController(text: widget.account?.label ?? '');
  late final _username = TextEditingController(
    text: widget.account?.username ?? '',
  );
  late String _provider = widget.account?.provider ?? 'GitHub';
  late String _method = widget.account?.method ?? 'System Git';
  bool _saving = false;
  bool _signingIn = false;
  bool get _busy => _saving || _signingIn;
  bool _signedIn = false;
  bool? _asDefault;

  bool get _isSavedDefault {
    final account = widget.account;
    return account != null &&
        widget.accounts.defaultForHost(_draft.host)?.id == account.id;
  }

  late final _id =
      widget.account?.id ?? DateTime.now().microsecondsSinceEpoch.toString();

  GitAccount get _draft => GitAccount(
    id: _id,
    provider: _provider,
    host: _host.text.trim().toLowerCase(),
    label: _label.text.trim(),
    username: _username.text.trim(),
    method: _method,
  );
  String? _error;

  @override
  void dispose() {
    _host.dispose();
    _label.dispose();
    _username.dispose();
    super.dispose();
  }

  String? _required(String? value) =>
      value == null || value.trim().isEmpty ? 'This field is required.' : null;

  String? _validateHost(String? value) {
    final host = value?.trim() ?? '';
    return RegExp(
          r'^[a-z0-9](?:[a-z0-9.-]*[a-z0-9])?$',
          caseSensitive: false,
        ).hasMatch(host)
        ? null
        : 'Enter a hostname without a scheme, path, or credentials.';
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) {
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.accounts.save(
        _draft,
        asDefault: widget.hostedAccess?.supports(_draft) == true
            ? _asDefault
            : false,
      );
      widget.onSaved?.call();
      if (mounted) Navigator.of(context).pop();
    } on StateError catch (error) {
      if (mounted) setState(() => _error = error.message.toString());
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Could not save the account. Check workspace storage and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _signIn() async {
    final access = widget.hostedAccess;
    final account = _draft;
    if (access == null || !access.supports(account)) return;
    if (account.username.isEmpty) {
      setState(() => _error = 'Enter your GitHub username before signing in.');
      return;
    }
    setState(() {
      _signingIn = true;
      _signedIn = false;
      _error = null;
    });
    try {
      await access.signIn(account);
      if (mounted) setState(() => _signedIn = true);
    } on HostedAccountFailure catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Could not start GitHub sign-in. Check Git and Git Credential Manager.',
        );
      }
    } finally {
      if (mounted) setState(() => _signingIn = false);
    }
  }

  static const _providers = {
    'GitHub': 'github.com',
    'Azure DevOps': 'dev.azure.com',
    'GitLab': 'gitlab.com',
    'Bitbucket': 'bitbucket.org',
    'Custom Git': '',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final layout = WorkspaceLayout.of(context);
    final wide = MediaQuery.sizeOf(context).width >= 560;
    Widget fieldPair(Widget first, Widget second) => wide
        ? Row(
            spacing: layout.md,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: first),
              Expanded(child: second),
            ],
          )
        : Column(
            spacing: layout.sm,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [first, second],
          );
    final title = widget.account == null ? 'Add credential' : 'Edit credential';
    final provider = WorkspaceDropdown<String>(
      value: _provider,
      label: 'Provider',
      options: {for (final name in _providers.keys) name: name},
      onChanged: _busy
          ? null
          : (value) {
              if (value == null) return;
              setState(() {
                _provider = value;
                _asDefault = null;
                _signedIn = false;
                _host.text = _providers[value]!;
              });
            },
    );
    final label = TextFormField(
      controller: _label,
      enabled: !_busy,
      decoration: const InputDecoration(
        labelText: 'Account label',
        hintText: 'e.g. Personal GitHub',
      ),
      validator: _required,
    );
    final host = TextFormField(
      controller: _host,
      enabled: !_busy,
      style: workspaceMono,
      decoration: const InputDecoration(labelText: 'Host'),
      validator: _validateHost,
      onChanged: (_) => setState(() {
        _signedIn = false;
        _asDefault = null;
      }),
    );
    final username = TextFormField(
      controller: _username,
      enabled: !_busy,
      style: workspaceMono,
      decoration: const InputDecoration(labelText: 'Username'),
      onChanged: (_) => setState(() => _signedIn = false),
      validator: (value) {
        final required = _required(value);
        if (required != null) return required;
        if (_draft.usesGitHubHttps && !_draft.hasValidGitHubUsername) {
          return 'Enter a valid GitHub.com username.';
        }
        return null;
      },
    );
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        title: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title),
                  Text(
                    'Saved locally. Authentication uses your system Git settings.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Close dialog',
              onPressed: _busy ? null : () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close),
            ),
          ],
        ),
        scrollable: true,
        content: SizedBox(
          width: layout.formWidth,
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: layout.md,
              children: [
                fieldPair(provider, label),
                fieldPair(host, username),
                Text(
                  'Authentication method',
                  style: theme.textTheme.labelMedium,
                ),
                SegmentedButton<String>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                      value: 'System Git',
                      label: Text('System Git'),
                    ),
                    ButtonSegment(
                      value: 'Existing SSH identity',
                      label: Text('Existing SSH identity'),
                    ),
                  ],
                  selected: {_method},
                  onSelectionChanged: _busy
                      ? null
                      : (selection) {
                          setState(() {
                            _method = selection.single;
                            _asDefault = null;
                            _signedIn = false;
                          });
                        },
                ),
                Text(
                  _method == 'System Git'
                      ? 'HTTPS remotes use Git’s configured credential helper.'
                      : 'SSH remotes use your SSH configuration and agent.',
                  style: theme.textTheme.bodySmall,
                ),
                if (widget.hostedAccess?.supports(_draft) ?? false)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: OutlinedButton.icon(
                      onPressed: _busy || _signedIn ? null : _signIn,
                      icon: Icon(_signedIn ? Icons.check : Icons.open_in_new),
                      label: Text(
                        _signedIn
                            ? 'GitHub account verified'
                            : _signingIn
                            ? 'Signing in…'
                            : 'Sign in with GitHub',
                      ),
                    ),
                  ),
                if (widget.hostedAccess?.supports(_draft) ?? false)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: const Text(
                      'Use by default for this host in Git Workspace',
                    ),
                    value: _asDefault ?? _isSavedDefault,
                    onChanged: _busy
                        ? null
                        : (enabled) => setState(() => _asDefault = enabled),
                  ),
                if (_error case final error?)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      error,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          OutlinedButton(
            onPressed: _busy ? null : () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: _busy ? null : _save,
            child: Text(
              _saving
                  ? 'Saving…'
                  : widget.account == null
                  ? 'Add credential'
                  : 'Save changes',
            ),
          ),
        ],
      ),
    );
  }
}
