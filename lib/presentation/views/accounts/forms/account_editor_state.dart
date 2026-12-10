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

  @override
  Widget build(BuildContext context) {
    final layout = WorkspaceLayout.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.account == null ? 'Add account' : 'Edit account'),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: layout.formWidth),
          child: Form(
            key: _form,
            child: ListView(
              padding: layout.pagePadding,
              children: [
                Card(
                  child: Padding(
                    padding: EdgeInsets.all(layout.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: layout.md,
                      children: [
                        DropdownButtonFormField<String>(
                          initialValue: _provider,
                          decoration: const InputDecoration(
                            labelText: 'Provider',
                          ),
                          items: [
                            for (final provider in [
                              'GitHub',
                              'GitLab',
                              'Azure DevOps',
                              'Bitbucket',
                              'Custom Git',
                            ])
                              DropdownMenuItem(
                                value: provider,
                                child: Text(provider),
                              ),
                          ],
                          onChanged: _saving
                              ? null
                              : (value) {
                                  if (value == null) return;
                                  setState(() {
                                    _provider = value;
                                    _host.text = switch (value) {
                                      'GitHub' => 'github.com',
                                      'GitLab' => 'gitlab.com',
                                      'Azure DevOps' => 'dev.azure.com',
                                      'Bitbucket' => 'bitbucket.org',
                                      _ => '',
                                    };
                                  });
                                },
                        ),
                        TextFormField(
                          controller: _host,
                          style: workspaceMono,
                          enabled: !_saving,
                          decoration: const InputDecoration(labelText: 'Host'),
                          validator: _validateHost,
                        ),
                        TextFormField(
                          controller: _label,
                          enabled: !_saving,
                          decoration: const InputDecoration(labelText: 'Label'),
                          validator: _required,
                        ),
                        TextFormField(
                          controller: _username,
                          style: workspaceMono,
                          enabled: !_saving,
                          decoration: const InputDecoration(
                            labelText: 'Username',
                          ),
                          validator: _required,
                        ),
                        DropdownButtonFormField<String>(
                          initialValue: _method,
                          decoration: const InputDecoration(
                            labelText: 'Authentication',
                          ),
                          items: [
                            for (final method in [
                              'System Git',
                              'Existing SSH identity',
                            ])
                              DropdownMenuItem(
                                value: method,
                                child: Text(method),
                              ),
                          ],
                          onChanged: _saving
                              ? null
                              : (value) => setState(() => _method = value!),
                        ),
                        if (_error != null)
                          Text(
                            _error!,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            TextButton(
                              onPressed: _saving
                                  ? null
                                  : () => Navigator.of(context).pop(),
                              child: const Text('Cancel'),
                            ),
                            FilledButton(
                              onPressed: _saving ? null : _save,
                              child: Text(_saving ? 'Saving…' : 'Save account'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
