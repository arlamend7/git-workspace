import 'package:material_ui/material_ui.dart';

import '../../../../domains/repositories/contracts/branch_operations.dart';
import '../../../../domains/repositories/models/branch_ref.dart';
import '../../../../domains/repositories/models/checkout.dart';
import '../../../../domains/repositories/models/git_failure.dart';
import '../../../../shared/themes/workspace_theme.dart';
import '../modals/create_branch_dialog.dart';
import '../modals/repository_action_error_dialog.dart';

class BranchesPage extends StatefulWidget {
  const BranchesPage({
    required this.checkout,
    required this.operations,
    required this.onChanged,
    this.onOpenTerminal,
    super.key,
  });

  final Checkout checkout;
  final BranchOperations operations;
  final Future<void> Function() onChanged;
  final VoidCallback? onOpenTerminal;

  @override
  State<BranchesPage> createState() => _BranchesPageState();
}

class _BranchesPageState extends State<BranchesPage> {
  List<BranchRef> _branches = [];
  String? _source;
  String _query = '';
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _create() async {
    final created = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => CreateBranchDialog(
        branches: _branches,
        create: (name, base, checkout) => widget.operations.createBranch(
          widget.checkout.path,
          name,
          base,
          checkout: checkout,
        ),
      ),
    );
    if (created == true && mounted) await _reload(repositoryChanged: true);
  }

  Future<bool> _switchBranch(BranchRef branch) async {
    do {
      try {
        await widget.operations.checkoutBranch(widget.checkout.path, branch);
        return true;
      } on GitFailure catch (error) {
        if (!mounted) return false;
        final retry = await showDialog<bool>(
          context: context,
          builder: (_) => RepositoryActionErrorDialog(
            title: 'Checkout failed',
            repositoryContext:
                '${widget.checkout.name} · ${branch.remote == null ? branch.name : '${branch.remote}/${branch.name}'}',
            failures: [error],
            onOpenTerminal: widget.onOpenTerminal,
          ),
        );
        if (retry != true) return false;
      }
    } while (mounted);
    return false;
  }

  Future<void> _reload({
    BranchRef? checkout,
    bool repositoryChanged = false,
  }) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (checkout != null && !await _switchBranch(checkout)) return;
      if (checkout != null || repositoryChanged) {
        if (!mounted) return;
        setState(() => _branches = []);
        await widget.onChanged();
      }
      final branches = await widget.operations.listBranches(
        widget.checkout.path,
      );
      if (!mounted) return;
      setState(() {
        _branches = branches;
        if (_source != '' &&
            !branches.any((branch) => branch.remote == _source)) {
          _source = null;
        }
      });
    } on GitFailure catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Could not update the branch list. Try refreshing.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final layout = WorkspaceLayout.of(context);
    final remotes = {for (final branch in _branches) ?branch.remote};
    final matches = _branches.where((branch) {
      return (_source == null || (branch.remote ?? '') == _source) &&
          branch.name.toLowerCase().contains(_query);
    }).toList();
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: 'Close',
            onPressed: _busy ? null : () => Navigator.of(context).pop(),
            icon: const Icon(Icons.arrow_back),
          ),
          title: const Text('Branches'),
          actions: [
            WorkspaceControlScope.region(
              region: WorkspaceControlContext.toolbar,
              child: Row(
                children: [
                  IconButton.outlined(
                    tooltip: 'Refresh branches',
                    onPressed: _busy ? null : _reload,
                    icon: const Icon(Icons.refresh),
                  ),
                  SizedBox(width: layout.sm),
                  FilledButton(
                    onPressed: _busy || _error != null && _branches.isEmpty
                        ? null
                        : _create,
                    child: const WorkspaceButtonLabel(
                      icon: Icon(Icons.add),
                      label: Text('New branch'),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(width: layout.md),
          ],
        ),
        body: Align(
          alignment: Alignment.topCenter,
          child: Padding(
            padding: EdgeInsets.all(layout.lg),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: layout.pageMaxWidth),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    spacing: layout.sm,
                    children: [
                      const Icon(Icons.folder_outlined, size: 18),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.checkout.name,
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            Text(widget.checkout.path, style: workspaceMono),
                          ],
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: layout.sm),
                  TextField(
                    decoration: const InputDecoration(
                      hintText: 'Filter branches…',
                      prefixIcon: Icon(Icons.search),
                    ),
                    onChanged: (query) =>
                        setState(() => _query = query.trim().toLowerCase()),
                  ),
                  SizedBox(height: layout.sm),
                  Wrap(
                    spacing: layout.sm,
                    children: [
                      for (final (source, label) in [
                        (null, 'All (${_branches.length})'),
                        (
                          '',
                          'Local (${_branches.where((b) => b.remote == null).length})',
                        ),
                        for (final remote in remotes)
                          (
                            remote,
                            '$remote (${_branches.where((b) => b.remote == remote).length})',
                          ),
                      ])
                        ChoiceChip(
                          visualDensity: VisualDensity.compact,
                          label: Text(label),
                          selected: source == _source,
                          onSelected: (selected) {
                            if (selected) setState(() => _source = source);
                          },
                        ),
                    ],
                  ),
                  if (_busy && (ModalRoute.isCurrentOf(context) ?? true))
                    const LinearProgressIndicator(
                      semanticsLabel: 'Updating branches',
                    ),
                  if (_error case final error?)
                    Semantics(liveRegion: true, child: Text(error)),
                  if (matches.isNotEmpty)
                    Expanded(
                      child: ListView.builder(
                        itemCount: matches.length,
                        itemBuilder: (context, index) {
                          final branch = matches[index];
                          final theme = Theme.of(context);
                          final colors = theme.colorScheme;
                          return Card(
                            key: ValueKey(branch.fullName),
                            margin: EdgeInsets.only(bottom: layout.xs),
                            shape: branch.isCurrent
                                ? layout.panelShape(
                                    BorderSide(color: colors.primary),
                                  )
                                : null,
                            child: Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: layout.sm + layout.xs,
                                vertical: layout.sm,
                              ),
                              child: Row(
                                spacing: layout.sm,
                                children: [
                                  Icon(
                                    branch.remote == null
                                        ? Icons.alt_route
                                        : Icons.cloud_outlined,
                                    size: 18,
                                    color: branch.isCurrent
                                        ? colors.primary
                                        : colors.onSurfaceVariant,
                                  ),
                                  Expanded(
                                    child: Wrap(
                                      spacing: layout.sm,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Text(
                                          branch.name,
                                          style: workspaceMono.copyWith(
                                            fontWeight: branch.isCurrent
                                                ? FontWeight.w700
                                                : null,
                                          ),
                                        ),
                                        if (branch.isCurrent)
                                          DecoratedBox(
                                            decoration: BoxDecoration(
                                              color: colors.primary,
                                              borderRadius:
                                                  BorderRadius.circular(100),
                                            ),
                                            child: Padding(
                                              padding: EdgeInsets.symmetric(
                                                horizontal: layout.sm,
                                                vertical: 2,
                                              ),
                                              child: Text(
                                                'Current',
                                                style: theme
                                                    .textTheme
                                                    .labelSmall
                                                    ?.copyWith(
                                                      color: colors.onPrimary,
                                                    ),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: colors.surfaceContainerLow,
                                      borderRadius: BorderRadius.circular(
                                        layout.sm,
                                      ),
                                    ),
                                    child: Padding(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: layout.sm,
                                        vertical: 2,
                                      ),
                                      child: Text(
                                        branch.remote ?? 'Local',
                                        style: workspaceMono.copyWith(
                                          fontSize: 11,
                                        ),
                                      ),
                                    ),
                                  ),
                                  if (!branch.isCurrent)
                                    WorkspaceControlScope.region(
                                      region:
                                          WorkspaceControlContext.inlineAction,
                                      child: OutlinedButton(
                                        onPressed: _busy
                                            ? null
                                            : () => _reload(checkout: branch),
                                        child: const Text('Checkout'),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    )
                  else if (!_busy && _error == null)
                    Padding(
                      padding: EdgeInsets.symmetric(vertical: layout.md),
                      child: Text(
                        _branches.isEmpty
                            ? 'This repository has no branches yet.'
                            : 'No branches match the current filter.',
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
