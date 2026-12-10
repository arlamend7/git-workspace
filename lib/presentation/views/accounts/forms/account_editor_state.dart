import 'package:material_ui/material_ui.dart';

import '../../../../domains/accounts/models/git_account.dart';
import '../../../../shared/themes/workspace_theme.dart';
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
        GitAccount(
          id:
              widget.account?.id ??
              DateTime.now().microsecondsSinceEpoch.toString(),
          provider: _provider,
          host: _host.text.trim().toLowerCase(),
          label: _label.text.trim(),
          username: _username.text.trim(),
          method: _method,
        ),
      );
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
    final title = widget.account == null ? 'Add credential' : 'Edit credential';
    final provider = DropdownButtonFormField<String>(
      initialValue: _provider,
      isExpanded: true,
      decoration: const InputDecoration(labelText: 'Provider'),
      items: [
        for (final name in _providers.keys)
          DropdownMenuItem(value: name, child: Text(name)),
      ],
      onChanged: _saving
          ? null
          : (value) {
              if (value == null) return;
              setState(() {
                _provider = value;
                _host.text = _providers[value]!;
              });
            },
    );
    final label = TextFormField(
      controller: _label,
      enabled: !_saving,
      decoration: const InputDecoration(
        labelText: 'Account label',
        hintText: 'e.g. Personal GitHub',
      ),
      validator: _required,
    );
    final host = TextFormField(
      controller: _host,
      enabled: !_saving,
      style: workspaceMono,
      decoration: const InputDecoration(labelText: 'Host'),
      validator: _validateHost,
    );
    final username = TextFormField(
      controller: _username,
      enabled: !_saving,
      style: workspaceMono,
      decoration: const InputDecoration(labelText: 'Username'),
      validator: _required,
    );
    return PopScope(
      canPop: !_saving,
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
              onPressed: _saving ? null : () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close),
            ),
          ],
        ),
        scrollable: true,
        content: SizedBox(
          width: layout.formWidth,
          child: Form(
            key: _form,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 360;
                final fieldWidth = wide
                    ? (constraints.maxWidth - layout.sm) / 2
                    : constraints.maxWidth;
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: layout.md,
                  children: [
                    Wrap(
                      spacing: layout.sm,
                      runSpacing: layout.sm,
                      children: [
                        for (final field in [provider, label, host, username])
                          SizedBox(width: fieldWidth, child: field),
                      ],
                    ),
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
                      onSelectionChanged: _saving
                          ? null
                          : (selection) {
                              setState(() => _method = selection.single);
                            },
                    ),
                    Text(
                      _method == 'System Git'
                          ? 'HTTPS remotes use Git’s configured credential helper.'
                          : 'SSH remotes use your SSH configuration and agent.',
                      style: theme.textTheme.bodySmall,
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
                );
              },
            ),
          ),
        ),
        actions: [
          OutlinedButton(
            onPressed: _saving ? null : () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: _saving ? null : _save,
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
