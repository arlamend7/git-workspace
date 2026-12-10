import 'package:material_ui/material_ui.dart';

import '../../../../domains/accounts/contracts/account_repository.dart';
import '../../../../domains/accounts/models/git_account.dart';
import '../../../../domains/repositories/contracts/clone_repository.dart';
import '../../../../domains/repositories/models/clone_request.dart';
import '../../../../features/settings/folders_section.dart';
import '../../../../shared/themes/workspace_theme.dart';
import '../../../../shared/widgets/workspace_dropdown.dart';

class CloneDialog extends StatefulWidget {
  const CloneDialog({
    required this.clone,
    this.chooseDirectory,
    this.initialDestination,
    this.initialUrl,
    this.accounts,
    super.key,
  });
  final CloneRepository clone;
  final ChooseDirectory? chooseDirectory;
  final String? initialDestination;
  final String? initialUrl;
  final AccountRepository? accounts;

  @override
  State<CloneDialog> createState() => _CloneDialogState();
}

class _CloneDialogState extends State<CloneDialog> {
  final _form = GlobalKey<FormState>();
  late final _url = TextEditingController(text: widget.initialUrl);
  late final _folder = TextEditingController(text: widget.initialDestination);
  bool _busy = false;
  String? _error;
  String? _accountId;

  @override
  void dispose() {
    _url.dispose();
    _folder.dispose();
    super.dispose();
  }

  Future<void> _clone() async {
    if (!_form.currentState!.validate()) return;
    final request = CloneRequest(
      url: _url.text.trim(),
      destination: _folder.text.trim(),
      accountId: _accountId,
    );
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.clone(request);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final layout = WorkspaceLayout.of(context);
    final url = _url.text.trim();
    final name = CloneRequest.checkoutName(url);
    final accounts = widget.accounts;
    final useGitHubAccounts =
        accounts != null && GitAccount.isGitHubHttpsRemote(url);
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        title: const Text('Clone from URL'),
        content: SizedBox(
          width: layout.formWidth,
          child: SingleChildScrollView(
            child: Form(
              key: _form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: layout.md,
                children: [
                  TextFormField(
                    controller: _url,
                    style: workspaceMono,
                    autofocus: true,
                    enabled: !_busy,
                    decoration: const InputDecoration(
                      labelText: 'Repository URL',
                      hintText: 'https://github.com/owner/repository.git',
                    ),
                    onChanged: (value) => setState(() {
                      if (!GitAccount.isGitHubHttpsRemote(value.trim())) {
                        _accountId = null;
                      }
                    }),
                    validator: (value) => name == null
                        ? 'Enter a valid HTTPS or SSH Git URL.'
                        : null,
                  ),
                  if (useGitHubAccounts)
                    ListenableBuilder(
                      listenable: accounts,
                      builder: (context, _) {
                        final compatible = {
                          for (final account in accounts.all)
                            if (account.usesGitHubHttps &&
                                account.hasValidGitHubUsername)
                              account.id: account.label,
                        };
                        final defaultAccount = accounts.defaultForHost(
                          'github.com',
                        );
                        return WorkspaceDropdown<String>(
                          key: ValueKey((
                            _accountId,
                            defaultAccount?.id,
                            compatible.keys.join(),
                          )),
                          value: compatible.containsKey(_accountId)
                              ? _accountId!
                              : '',
                          label: 'Credential',
                          options: {
                            '': defaultAccount == null
                                ? 'System Git configuration'
                                : 'Host default · ${defaultAccount.label}',
                            ...compatible,
                          },
                          onChanged: _busy
                              ? null
                              : (id) => setState(
                                  () => _accountId = id == '' ? null : id,
                                ),
                        );
                      },
                    )
                  else
                    InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'Credential',
                      ),
                      child: Text(
                        name != null &&
                                Uri.tryParse(_url.text.trim())?.scheme !=
                                    'https'
                            ? 'System SSH configuration'
                            : 'System Git configuration',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  TextFormField(
                    controller: _folder,
                    style: workspaceMono,
                    enabled: !_busy,
                    decoration: InputDecoration(
                      labelText: 'Destination folder',
                      suffixIcon: widget.chooseDirectory == null
                          ? null
                          : IconButton(
                              tooltip: 'Choose destination folder',
                              onPressed: _busy
                                  ? null
                                  : () async {
                                      final value =
                                          await widget.chooseDirectory!();
                                      if (value != null && mounted) {
                                        setState(() => _folder.text = value);
                                      }
                                    },
                              icon: const Icon(Icons.folder_open),
                            ),
                    ),
                    onChanged: (_) => setState(() {}),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Choose a destination.'
                        : null,
                  ),
                  if (_folder.text.trim().isNotEmpty && name != null)
                    Text('New folder: $name in ${_folder.text.trim()}'),
                  if (_busy)
                    const LinearProgressIndicator(
                      semanticsLabel: 'Cloning repository',
                    ),
                  if (_error != null)
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        _error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          OutlinedButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: _busy ? null : _clone,
            child: const Text('Clone'),
          ),
        ],
      ),
    );
  }
}
