import '../../../../shared/widgets/folder_picker_row.dart';

import 'package:material_ui/material_ui.dart';

import '../../../../domains/accounts/contracts/account_repository.dart';
import '../../../../domains/accounts/models/git_account.dart';
import '../../../../domains/repositories/contracts/clone_repository.dart';
import '../../../../domains/repositories/models/clone_request.dart';
import '../../../../domains/repositories/models/git_remote.dart';
import '../../../../domains/repositories/services/repositories.dart';
import '../../../../domains/settings/app_settings.dart';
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
    this.repositories,
    this.preferredTransport = CloneTransport.automatic,
    super.key,
  });

  final CloneRepository clone;
  final ChooseDirectory? chooseDirectory;
  final String? initialDestination;
  final String? initialUrl;
  final AccountRepository? accounts;
  final Repositories? repositories;
  final CloneTransport preferredTransport;

  @override
  State<CloneDialog> createState() => _CloneDialogState();
}

class _CloneDialogState extends State<CloneDialog> {
  final _form = GlobalKey<FormState>();
  late final _url = TextEditingController(text: widget.initialUrl);
  late final _folder = TextEditingController(text: widget.initialDestination);
  // Start with the URL field when there is nothing to pick from, so a first
  // clone does not require finding the "Enter URL manually" link.
  late bool _manual =
      (widget.repositories?.clonable.isEmpty ?? true) ||
      widget.initialUrl != null &&
          !(widget.repositories?.clonable.any(
                (repo) => repo.url == widget.initialUrl,
              ) ??
              false);
  bool _busy = false;
  String? _error;
  String? _accountId;

  @override
  void dispose() {
    _url.dispose();
    _folder.dispose();
    super.dispose();
  }

  String? _compatibleUrl(GitAccount account, String catalogUrl) {
    if (account.matchesGitRemote(catalogUrl)) return catalogUrl;
    final configured = account.repositoryUrl;
    final identity = identifyRemote(catalogUrl);
    if (configured != null &&
        identity != null &&
        identifyRemote(configured) == identity &&
        account.matchesGitRemote(configured)) {
      return configured;
    }
    return null;
  }

  Future<void> _clone(String url, String? accountId) async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.clone(
        CloneRequest(
          url: url,
          destination: _folder.text.trim(),
          accountId: accountId,
        ),
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.accounts, widget.repositories]),
    builder: (context, _) {
      final repositories = widget.repositories;
      final all = repositories?.clonable ?? [];
      final accounts = widget.accounts;
      final compatible = {
        for (final account in accounts?.all ?? const <GitAccount>[])
          if (account.hasGitCredential) account.id: account.label,
      };
      final manual = _manual || repositories == null;
      final catalog = [
        for (final repo in all)
          if (_accountId == null || repo.accountIds.contains(_accountId)) repo,
      ];
      final selected = catalog
          .where(
            (repo) =>
                identifyRemote(repo.url) == identifyRemote(_url.text.trim()),
          )
          .firstOrNull;
      final catalogUrl = manual ? _url.text.trim() : selected?.url ?? '';
      final defaultAccount = accounts?.defaultForRemoteUrl(catalogUrl);
      final usable = {
        if (!manual && selected != null && accounts != null)
          for (final id in selected.accountIds)
            if (accounts.find(id) case final account?)
              if (_compatibleUrl(account, selected.cloneUrls[id] ?? catalogUrl)
                  case final url?)
                id: (account: account, url: url),
      };
      final ordered = [?usable[defaultAccount?.id], ...usable.values];
      final preferred = ordered
          .where(
            (match) => switch (widget.preferredTransport) {
              CloneTransport.automatic => false,
              CloneTransport.https => match.url.startsWith('https://'),
              CloneTransport.ssh => !match.url.startsWith('https://'),
            },
          )
          .firstOrNull;
      final automatic =
          preferred ??
          ordered.where((match) => match.url == catalogUrl).firstOrNull ??
          ordered.firstOrNull;
      final accountId = _accountId ?? automatic?.account.id;
      final url = manual ? catalogUrl : (usable[accountId]?.url ?? catalogUrl);
      final advertisedAccount = automatic?.account ?? defaultAccount;
      final unavailable =
          !manual &&
          selected != null &&
          _accountId != null &&
          !usable.containsKey(_accountId);
      final name = CloneRequest.checkoutName(url);
      final layout = WorkspaceLayout.of(context);
      return PopScope(
        canPop: !_busy,
        child: AlertDialog(
          title: const Text('Clone repository'),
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
                  const Text('Destination folder'),
                  FolderPickerRow(
                    label: 'Choose destination folder',
                    onPick: _busy || widget.chooseDirectory == null
                        ? null
                        : () async {
                            final value = await widget.chooseDirectory!();
                            if (value != null && mounted) _folder.text = value;
                          },
                    field: TextFormField(
                      controller: _folder,
                      enabled: !_busy,
                      textAlignVertical: TextAlignVertical.center,
                      decoration: FolderPickerRow.fieldDecoration.copyWith(
                        hintText: 'Destination folder',
                        constraints: BoxConstraints(
                          minHeight: layout.controlHeight,
                        ),
                        errorBorder: InputBorder.none,
                        focusedErrorBorder: InputBorder.none,
                      ),
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                          ? 'Choose a destination.'
                          : null,
                    ),
                  ),
                  if (accounts != null)
                    WorkspaceDropdown<String>(
                      key: ValueKey((
                        _accountId,
                        advertisedAccount?.id,
                        compatible.keys.join(','),
                      )),
                      value: compatible.containsKey(_accountId)
                          ? _accountId!
                          : '',
                      label: 'Credential',
                      options: {
                        '': advertisedAccount == null
                            ? 'Automatic / system Git'
                            : 'Automatic · default ${advertisedAccount.label}',
                        ...compatible,
                      },
                      onChanged: _busy
                          ? null
                          : (id) => setState(
                              () => _accountId = id == '' ? null : id,
                            ),
                    )
                  else
                    InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'Credential',
                      ),
                      child: Text(
                        Uri.tryParse(url)?.scheme == 'https'
                            ? 'System Git configuration'
                            : 'System Git or SSH configuration',
                      ),
                    ),
                  if (!manual)
                    WorkspaceDropdown<String>(
                      key: ValueKey((
                        selected?.url,
                        _accountId,
                        catalog.length,
                      )),
                      label: 'Repository',
                      value: selected?.url ?? '',
                      options: {
                        '': catalog.isEmpty
                            ? 'No repositories for this credential'
                            : 'Choose a repository',
                        for (final repo in catalog) repo.url: repo.name,
                      },
                      onChanged: _busy || catalog.isEmpty
                          ? null
                          : (value) => setState(() => _url.text = value ?? ''),
                    )
                  else
                    TextFormField(
                      controller: _url,
                      enabled: !_busy,
                      decoration: const InputDecoration(
                        labelText: 'Repository URL',
                        hintText: 'https://github.com/owner/repository.git',
                      ),
                      onChanged: (_) => setState(() {}),
                      validator: (_) {
                        if (name == null) {
                          return 'Enter a valid HTTPS or SSH Git URL.';
                        }
                        if (_accountId case final id?
                            when accounts?.find(id)?.matchesGitRemote(url) !=
                                true) {
                          return 'Choose a credential that matches this repository.';
                        }
                        return null;
                      },
                    ),
                  // Nothing to choose from: the toggle would only lead to a
                  // disabled list.
                  if (all.isNotEmpty)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton(
                        onPressed: _busy
                            ? null
                            : () => setState(() => _manual = !_manual),
                        child: Text(
                          manual
                              ? 'Choose from repositories'
                              : 'Enter URL manually',
                        ),
                      ),
                    ),
                  if (all.isEmpty && accounts?.all.isNotEmpty == true)
                    Text(
                      repositories?.refreshing == true
                          ? 'Loading hosted repositories…'
                          : 'No clonable repositories were loaded. Check the saved credential in Accounts and refresh the repository list.',
                    ),
                  if (unavailable)
                    const Text(
                      'Choose a credential that matches this repository.',
                    ),
                  if (_folder.text.trim().isNotEmpty && name != null)
                    Text('New folder: $name in ${_folder.text.trim()}'),
                  if (_busy)
                    const LinearProgressIndicator(
                      semanticsLabel: 'Cloning repository',
                    ),
                  if (_error case final error?)
                    Semantics(liveRegion: true, child: Text(error)),
                ],
              ),
            ),
          ),
          actions: [
            OutlinedButton(
              onPressed: _busy ? null : () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: _busy || unavailable || (!manual && selected == null)
                  ? null
                  : () => _clone(url, accountId),
              child: const Text('Clone'),
            ),
          ],
        ),
      );
    },
  );
}
