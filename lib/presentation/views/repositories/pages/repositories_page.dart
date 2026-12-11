import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../../../domains/accounts/contracts/account_repository.dart';
import '../../../../domains/repositories/models/catalog_repository.dart';
import '../../../../domains/repositories/models/checkout.dart';
import '../../../../domains/repositories/services/repositories.dart';
import '../../../../domains/repositories/services/repository_credential_filter.dart';
import '../../../../domains/settings/app_settings.dart';
import '../../../../domains/settings/settings_service.dart';
import '../../../../shared/themes/workspace_theme.dart';
import '../../../../shared/widgets/workspace_page.dart';
import '../widgets/repository_action_menu.dart';

enum _Filter { all, downloaded, clonable }

class RepositoriesPage extends StatefulWidget {
  const RepositoriesPage({
    required this.repositories,
    this.onClone,
    this.accounts,
    this.onLink,
    this.onAutoDiscover,
    this.onLinkCatalog,
    this.onCloneUrl,
    this.actions = const {},
    super.key,
  });
  final Repositories repositories;
  final AccountRepository? accounts;
  final VoidCallback? onClone;
  final VoidCallback? onLink;
  final VoidCallback? onAutoDiscover;
  final ValueChanged<CatalogRepository>? onLinkCatalog;
  final ValueChanged<String>? onCloneUrl;
  final Map<RepositoryAction, FutureOr<void> Function(Checkout)> actions;

  @override
  State<RepositoriesPage> createState() => _RepositoriesPageState();
}

class _RepositoriesPageState extends State<RepositoriesPage> {
  var _filter = _Filter.all;
  var _query = '';
  String? _expandedPath;

  final _running = <String, RepositoryAction>{};

  final _credentialFilters = <CredentialFilter>{};

  @override
  void initState() {
    super.initState();
    final settings = SettingsService(widget.repositories.store);
    if (settings.read(AppSettings.rememberRepositoryFilters)) {
      final view = settings.read(AppSettings.repositoryView);
      _filter =
          _Filter.values.where((option) => option.name == view).firstOrNull ??
          _Filter.all;
      final saved = settings
          .read(AppSettings.repositoryCredentialFilters)
          .toSet();
      _credentialFilters.addAll(
        _credentialOptions.keys.where(
          (filter) => saved.contains(_filterKey(filter)),
        ),
      );
    }
    widget.accounts?.addListener(_accountsChanged);
  }

  @override
  void didUpdateWidget(covariant RepositoriesPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.accounts != widget.accounts) {
      oldWidget.accounts?.removeListener(_accountsChanged);
      widget.accounts?.addListener(_accountsChanged);
      _credentialFilters.retainAll(_credentialOptions.keys);
    }
  }

  @override
  void dispose() {
    widget.accounts?.removeListener(_accountsChanged);
    super.dispose();
  }

  void _accountsChanged() {
    if (!mounted) return;
    final removed = _credentialFilters.difference(
      _credentialOptions.keys.toSet(),
    );
    setState(() => _credentialFilters.removeAll(removed));
    if (removed.isNotEmpty) unawaited(_rememberFilters());
  }

  String _filterKey(CredentialFilter filter) => jsonEncode([
    filter.relationship.name,
    filter.accountId,
    filter.credentialId,
  ]);

  Future<void> _rememberFilters() async {
    final settings = SettingsService(widget.repositories.store);
    if (!settings.read(AppSettings.rememberRepositoryFilters)) return;
    final view = _filter.name;
    final filters = _credentialFilters.map(_filterKey).toList();
    try {
      await settings.edit((draft) {
        if (!draft.read(AppSettings.rememberRepositoryFilters)) return;
        draft.write(AppSettings.repositoryView, view);
        draft.write(AppSettings.repositoryCredentialFilters, filters);
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not remember repository filters.'),
          ),
        );
      }
    }
  }

  void _changeFilters(VoidCallback change) {
    setState(change);
    unawaited(_rememberFilters());
  }

  Map<CredentialFilter, String> get _credentialOptions {
    final accounts = widget.accounts?.all;
    if (accounts == null) return const {};
    return {
      for (final account in accounts) ...{
        RepositoryCredentialFilter.forAccount(account.id):
            '${account.provider} · ${account.contextualLabel(accounts)}',
        for (final credential in account.credentials)
          RepositoryCredentialFilter.forCredential(account.id, credential.id):
              '    ${credential.method.label}',
      },
      RepositoryCredentialFilter.forRelationship(CredentialRelationship.system):
          'System credentials',
      RepositoryCredentialFilter.forRelationship(
        CredentialRelationship.unmanaged,
      ): 'No managed credential',
      RepositoryCredentialFilter.forRelationship(
        CredentialRelationship.authenticationRequired,
      ): 'Authentication required',
    };
  }

  Widget _credentialMenu() => MenuAnchor(
    menuChildren: [
      MenuItemButton(
        onPressed: _credentialFilters.isEmpty
            ? null
            : () => _changeFilters(_credentialFilters.clear),
        child: const Text('All credentials'),
      ),
      for (final option in _credentialOptions.entries)
        CheckboxMenuButton(
          value: _credentialFilters.contains(option.key),
          closeOnActivate: false,
          onChanged: (selected) => _changeFilters(() {
            if (selected == true) {
              _credentialFilters.add(option.key);
            } else {
              _credentialFilters.remove(option.key);
            }
          }),
          child: Text(option.value),
        ),
    ],
    builder: (context, controller, child) => OutlinedButton.icon(
      onPressed: () =>
          controller.isOpen ? controller.close() : controller.open(),
      icon: const Icon(Icons.filter_list),
      label: Text(
        _credentialFilters.isEmpty
            ? 'Credentials'
            : 'Credentials (${_credentialFilters.length})',
      ),
    ),
  );

  Future<void> _runAction(RepositoryAction action, Checkout repo) async {
    final callback = widget.actions[action];
    if (callback == null) return;
    if (!action.isGitOperation) {
      await callback(repo);
      return;
    }
    if (_running.containsKey(repo.path)) return;
    setState(() => _running[repo.path] = action);
    try {
      await callback(repo);
    } finally {
      if (mounted) setState(() => _running.remove(repo.path));
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.repositories,
    builder: (context, _) {
      final layout = WorkspaceLayout.of(context);
      final theme = Theme.of(context);
      final colors = theme.colorScheme;
      final repositories = widget.repositories;
      final visible = ModalRoute.isCurrentOf(context) ?? true;
      final accountRepository = widget.accounts;
      final relationshipQuery =
          accountRepository != null && _credentialFilters.isNotEmpty
          ? RepositoryCredentialFilter(accountRepository)
          : null;
      final checkouts = repositories.checkouts
          .where(
            (repo) =>
                (repo.name.toLowerCase().contains(_query) ||
                    repo.path.toLowerCase().contains(_query)) &&
                (relationshipQuery == null ||
                    relationshipQuery
                        .forCheckout(repo)
                        .any(_credentialFilters.contains)),
          )
          .toList();
      final catalog = repositories.clonable
          .where(
            (repo) =>
                repo.name.toLowerCase().contains(_query) &&
                (relationshipQuery == null ||
                    relationshipQuery
                        .forCatalog(repo)
                        .any(_credentialFilters.contains)),
          )
          .toList();
      return WorkspacePage(
        children: [
          WorkspacePageHeading(
            title: 'Repositories',
            description: 'Manage your local and remote repositories.',
            actions: [
              IconButton.outlined(
                tooltip: 'Refresh repositories',
                onPressed: repositories.refreshing
                    ? null
                    : repositories.refresh,
                icon: const Icon(Icons.refresh),
              ),
              if (widget.onAutoDiscover != null)
                OutlinedButton.icon(
                  onPressed: widget.onAutoDiscover,
                  icon: const Icon(Icons.folder_open),
                  label: const Text('Auto-discover'),
                )
              else if (widget.onLink != null)
                OutlinedButton.icon(
                  onPressed: widget.onLink,
                  icon: const Icon(Icons.folder_open),
                  label: const Text('Link existing folder'),
                ),
              if (widget.onClone != null)
                FilledButton.icon(
                  onPressed: widget.onClone,
                  icon: const Icon(Icons.add),
                  label: const Text('Clone'),
                ),
            ],
          ),
          TextField(
            style: theme.textTheme.bodySmall,
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search, size: 16),
              labelText: 'Search repositories',
            ),
            onChanged: (value) =>
                setState(() => _query = value.trim().toLowerCase()),
          ),
          SizedBox(height: layout.sm),
          Wrap(
            spacing: layout.sm,
            runSpacing: layout.xs,
            children: [
              for (final (filter, label) in [
                (_Filter.all, 'All (${checkouts.length + catalog.length})'),
                (_Filter.downloaded, 'Downloaded (${checkouts.length})'),
                (_Filter.clonable, 'Clonable (${catalog.length})'),
              ])
                ChoiceChip(
                  label: Text(label),
                  selected: _filter == filter,
                  onSelected: (_) => _changeFilters(() => _filter = filter),
                ),
              if (widget.accounts != null) _credentialMenu(),
            ],
          ),
          SizedBox(height: layout.md),
          if (visible && repositories.refreshing)
            const LinearProgressIndicator(
              semanticsLabel: 'Refreshing repositories',
            ),
          for (final warning in repositories.warnings)
            Padding(
              padding: EdgeInsets.symmetric(vertical: layout.sm),
              child: Text(warning, style: TextStyle(color: colors.error)),
            ),
          if (_filter != _Filter.clonable)
            for (final repo in checkouts)
              Card(
                key: ValueKey(repo.path),
                shape: _expandedPath == repo.path
                    ? layout.panelShape(BorderSide(color: colors.primary))
                    : null,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: layout.md,
                        vertical: layout.listRowPadding,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        spacing: layout.sm,
                        children: [
                          const WorkspaceItemIcon(Icons.folder_outlined),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: layout.xs,
                              children: [
                                Text(
                                  repo.name,
                                  style: theme.textTheme.titleSmall,
                                ),
                                Row(
                                  spacing: layout.xs,
                                  children: [
                                    const Tooltip(
                                      message: 'Folder path',
                                      child: Icon(Icons.folder_open, size: 14),
                                    ),
                                    Expanded(
                                      child: Text(
                                        repo.path,
                                        style: workspaceMono,
                                      ),
                                    ),
                                  ],
                                ),
                                Wrap(
                                  spacing: layout.sm,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      spacing: layout.xs,
                                      children: [
                                        const Tooltip(
                                          message: 'Current branch',
                                          child: Icon(
                                            Icons.alt_route,
                                            size: 14,
                                          ),
                                        ),
                                        Flexible(
                                          child: Text(
                                            repo.branch ?? 'Detached HEAD',
                                            style: workspaceMono,
                                          ),
                                        ),
                                      ],
                                    ),
                                    if (repo.changedFiles > 0)
                                      Text(
                                        '${repo.changedFiles} ${repo.changedFiles == 1 ? 'change' : 'changes'}',
                                        style: TextStyle(
                                          color: colors.tertiary,
                                        ),
                                      ),
                                    if ((repo.ahead ?? 0) > 0)
                                      Text('${repo.ahead} outgoing'),
                                    if ((repo.behind ?? 0) > 0)
                                      Text(
                                        '${repo.behind} incoming',
                                        style: TextStyle(color: colors.primary),
                                      ),
                                    if (repo.ahead == null)
                                      const Text('No upstream'),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          WorkspaceControlScope.region(
                            region: WorkspaceControlContext.cardHeader,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (widget.actions.containsKey(
                                  RepositoryAction.synchronize,
                                ))
                                  IconButton(
                                    tooltip: 'Synchronize ${repo.name}',
                                    onPressed: _running.containsKey(repo.path)
                                        ? null
                                        : () => _runAction(
                                            RepositoryAction.synchronize,
                                            repo,
                                          ),
                                    icon: const Icon(Icons.sync),
                                  ),
                                if (widget.actions.containsKey(
                                  RepositoryAction.openFolder,
                                ))
                                  IconButton(
                                    tooltip: 'Open folder for ${repo.name}',
                                    onPressed: () => _runAction(
                                      RepositoryAction.openFolder,
                                      repo,
                                    ),
                                    icon: const Icon(Icons.folder_open),
                                  ),
                                IconButton(
                                  tooltip: _expandedPath == repo.path
                                      ? 'Hide actions for ${repo.name}'
                                      : 'Show actions for ${repo.name}',
                                  isSelected: _expandedPath == repo.path,
                                  icon: Icon(
                                    theme.platform == TargetPlatform.macOS
                                        ? Icons.more_horiz
                                        : Icons.more_vert,
                                  ),
                                  onPressed: () => setState(() {
                                    _expandedPath = _expandedPath == repo.path
                                        ? null
                                        : repo.path;
                                  }),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_running[repo.path] case final running? when visible)
                      LinearProgressIndicator(
                        minHeight: 2,
                        semanticsLabel: '${running.label} in progress',
                      ),
                    AnimatedSwitcher(
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 240),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInOutCubic,
                      transitionBuilder: (child, animation) => SizeTransition(
                        sizeFactor: animation,
                        alignment: Alignment.topCenter,
                        child: FadeTransition(opacity: animation, child: child),
                      ),
                      layoutBuilder: (current, previous) => Stack(
                        alignment: Alignment.topCenter,
                        children: [
                          for (final child in previous)
                            ExcludeSemantics(
                              child: ExcludeFocus(
                                child: IgnorePointer(child: child),
                              ),
                            ),
                          ?current,
                        ],
                      ),
                      child: _expandedPath == repo.path
                          ? RepositoryActionMenu(
                              checkout: repo,
                              hostedLinks: repositories.hostedLinks(repo),
                              actions: {
                                for (final action in widget.actions.keys)
                                  action: (repo) => _runAction(action, repo),
                              },
                              accounts: widget.accounts,
                              gitBusy: _running.containsKey(repo.path),
                            )
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
              ),
          if (_filter != _Filter.downloaded)
            for (final repo in catalog)
              Card(
                child: ListTile(
                  visualDensity: layout.compactLists
                      ? VisualDensity.compact
                      : null,
                  contentPadding: EdgeInsets.symmetric(horizontal: layout.md),
                  leading: const WorkspaceItemIcon(Icons.cloud_outlined),
                  title: Text(repo.name, overflow: TextOverflow.ellipsis),
                  subtitle: Text(
                    [
                      for (final id in repo.accountIds)
                        if (widget.accounts?.find(id) case final account?)
                          account.label,
                    ].join(', '),
                  ),
                  trailing: WorkspaceControlScope.region(
                    region: WorkspaceControlContext.listActions,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: layout.xs,
                      children: [
                        if (widget.onLinkCatalog != null)
                          OutlinedButton(
                            onPressed: () => widget.onLinkCatalog!(repo),
                            child: const WorkspaceButtonLabel(
                              icon: Icon(Icons.link),
                              label: Text('Link'),
                            ),
                          ),
                        if (widget.onCloneUrl != null)
                          OutlinedButton(
                            onPressed: () => widget.onCloneUrl!(repo.url),
                            child: const WorkspaceButtonLabel(
                              icon: Icon(Icons.add),
                              label: Text('Clone'),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
          if (_filter == _Filter.clonable &&
              _query.isEmpty &&
              repositories.clonable.isEmpty &&
              !repositories.refreshing &&
              repositories.catalog.isEmpty &&
              repositories.hostedWarnings.isEmpty &&
              widget.accounts != null)
            const Text(
              'Connect a credential in Accounts, then refresh Repositories.',
            ),
          if ((_filter == _Filter.clonable || checkouts.isEmpty) &&
              (_filter == _Filter.downloaded || catalog.isEmpty))
            Padding(
              padding: layout.emptyPadding,
              child: Text(
                _query.isEmpty &&
                        _credentialFilters.isEmpty &&
                        repositories.roots.isEmpty &&
                        _filter != _Filter.clonable
                    ? widget.onAutoDiscover != null
                          ? 'Use Auto-discover or add monitored folders in Settings.'
                          : widget.onLink != null
                          ? 'Link an existing folder or add monitored folders in Settings.'
                          : 'Add monitored folders in Settings to discover local repositories.'
                    : 'No repositories match this view.',
              ),
            ),
        ],
      );
    },
  );
}
