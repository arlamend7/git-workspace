import 'package:material_ui/material_ui.dart';

import '../../../../domains/accounts/contracts/account_repository.dart';
import '../../../../domains/repositories/contracts/synchronize_operations.dart';
import '../../../../domains/repositories/models/checkout.dart';
import '../../../../domains/repositories/models/git_failure.dart';
import '../../../../domains/repositories/models/git_remote.dart';
import '../../../../domains/repositories/models/remote_outcome.dart';
import '../../../../shared/themes/workspace_theme.dart';
import '../widgets/repository_action_menu.dart';

enum SyncMode { fetch, pull }

class SynchronizeDialog extends StatefulWidget {
  const SynchronizeDialog({
    required this.checkout,
    required this.operations,
    required this.onCompleted,
    this.accounts,
    this.initialMode = SyncMode.fetch,
    super.key,
  });

  final Checkout checkout;
  final AccountRepository? accounts;
  final SynchronizeOperations operations;
  final Future<void> Function() onCompleted;
  final SyncMode initialMode;

  @override
  State<SynchronizeDialog> createState() => _SynchronizeDialogState();
}

class _SynchronizeDialogState extends State<SynchronizeDialog> {
  late var _mode = widget.initialMode;
  late final _selected = {
    for (final remote in widget.checkout.remotes)
      if (remote.url.isNotEmpty) remote.name,
  };
  bool _busy = false;
  bool _finished = false;
  String? _result;
  List<RemoteOutcome> _outcomes = [];

  String? get _unavailable {
    final checkout = widget.checkout;
    if (_mode == SyncMode.pull) {
      return RepositoryAction.pull.unavailableReason(checkout);
    }
    return RepositoryAction.fetch.unavailableReason(checkout) ??
        (_selected.isEmpty ? 'Select a remote to fetch.' : null);
  }

  GitRemote? get _pullRemote {
    for (final remote in widget.checkout.remotes) {
      if (remote.name == widget.checkout.upstreamRemote) return remote;
    }
    return null;
  }

  void _clearResult() {
    _finished = false;
    _result = null;
    _outcomes = [];
  }

  Future<void> _run() async {
    if (_busy || _unavailable != null) return;
    final mode = _mode;
    final selected = Set<String>.of(_selected);
    setState(() {
      _clearResult();
      _busy = true;
    });
    String result;
    List<RemoteOutcome> outcomes = [];
    try {
      if (mode == SyncMode.fetch) {
        final attempted = await widget.operations.fetch(
          widget.checkout,
          only: selected,
        );
        final reported = attempted.map((outcome) => outcome.remote).toSet();
        outcomes = [
          ...attempted,
          for (final name in selected.difference(reported))
            RemoteOutcome(name, error: 'Remote no longer available.'),
        ];
        final failed = outcomes
            .where((outcome) => outcome.error != null)
            .length;
        result = failed == 0
            ? 'Fetch complete.'
            : 'Fetched ${outcomes.length - failed} of ${outcomes.length} remotes.';
      } else {
        await widget.operations.pull(widget.checkout);
        result = 'Fast-forward pull complete.';
      }
    } on GitFailure catch (error) {
      result = error.message;
    } catch (_) {
      result = 'Git could not synchronize this repository.';
    }
    try {
      await widget.onCompleted();
    } catch (_) {
      result = '$result Refresh the repository list to see the latest status.';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _finished = true;
      _result = result;
      _outcomes = outcomes;
    });
  }

  @override
  Widget build(BuildContext context) {
    final layout = WorkspaceLayout.of(context);
    final checkout = widget.checkout;
    final fetching = _mode == SyncMode.fetch;
    final pullRemote = _pullRemote;
    final reason = _unavailable;
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        title: Text('Synchronize ${checkout.name}'),
        scrollable: true,
        content: SizedBox(
          width: layout.formWidth,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: layout.sm,
            children: [
              Text(checkout.path, style: workspaceMono),
              Wrap(
                spacing: layout.sm,
                children: [
                  for (final (mode, label) in [
                    (SyncMode.fetch, 'Fetch only'),
                    (SyncMode.pull, 'Fast-forward pull'),
                  ])
                    ChoiceChip(
                      label: Text(label),
                      selected: _mode == mode,
                      onSelected: _busy
                          ? null
                          : (selected) {
                              if (selected) {
                                setState(() {
                                  _mode = mode;
                                  _clearResult();
                                });
                              }
                            },
                    ),
                ],
              ),
              if (fetching)
                for (final remote in checkout.remotes)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(remote.name),
                    subtitle: Text(
                      remote.url.isEmpty
                          ? 'Remove embedded credentials from the remote URL.'
                          : remoteCredentialLabel(
                              remote,
                              accounts: widget.accounts,
                              path: checkout.path,
                            ),
                    ),
                    value: _selected.contains(remote.name),
                    onChanged: _busy || remote.url.isEmpty
                        ? null
                        : (checked) {
                            setState(() {
                              if (checked == true) {
                                _selected.add(remote.name);
                              } else {
                                _selected.remove(remote.name);
                              }
                              _clearResult();
                            });
                          },
                  )
              else if (reason == null)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    checkout.upstream ?? 'Upstream of ${checkout.branch}',
                  ),
                  subtitle: Text(
                    pullRemote == null
                        ? 'System Git configuration'
                        : remoteCredentialLabel(
                            pullRemote,
                            accounts: widget.accounts,
                            path: checkout.path,
                          ),
                  ),
                ),
              if (reason != null) Text(reason),
              if (_busy)
                LinearProgressIndicator(
                  semanticsLabel: fetching
                      ? 'Fetching remotes'
                      : 'Pulling branch',
                ),
              if (_result case final result?)
                Semantics(liveRegion: true, child: Text(result)),
              for (final outcome in _outcomes)
                Text('${outcome.remote}: ${outcome.error ?? 'Fetched'}'),
            ],
          ),
        ),
        actions: [
          OutlinedButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: Text(_finished ? 'Close' : 'Cancel'),
          ),
          FilledButton(
            onPressed: _busy || reason != null ? null : _run,
            child: Text(fetching ? 'Fetch' : 'Pull'),
          ),
        ],
      ),
    );
  }
}
