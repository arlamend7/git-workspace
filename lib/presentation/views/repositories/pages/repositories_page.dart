import 'package:material_ui/material_ui.dart';

import '../../../../domains/accounts/contracts/account_repository.dart';
import '../../../../domains/repositories/models/checkout.dart';
import '../../../../domains/repositories/services/repositories.dart';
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
    this.onCloneUrl,
    this.actions = const {},
    super.key,
  });
  final Repositories repositories;
  final AccountRepository? accounts;
  final VoidCallback? onClone;
  final VoidCallback? onLink;
  final ValueChanged<String>? onCloneUrl;
  final Map<RepositoryAction, ValueChanged<Checkout>> actions;

  @override
  State<RepositoriesPage> createState() => _RepositoriesPageState();
}

class _RepositoriesPageState extends State<RepositoriesPage> {
  var _filter = _Filter.all;
  var _query = '';
  String? _expandedPath;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.repositories,
    builder: (context, _) {
      final layout = WorkspaceLayout.of(context);
      final theme = Theme.of(context);
      final colors = theme.colorScheme;
      final repositories = widget.repositories;
      final checkouts = repositories.checkouts
          .where(
            (repo) =>
                repo.name.toLowerCase().contains(_query) ||
                repo.path.toLowerCase().contains(_query),
          )
          .toList();
      String gitHubKey(String url) => url
          .toLowerCase()
          .replaceFirst(
            RegExp(
              r'^(https://github\.com/|ssh://git@github\.com/|git@github\.com:)',
            ),
            '',
          )
          .replaceFirst(RegExp(r'\.git/?$|/$'), '');
      final downloaded = {
        for (final checkout in repositories.checkouts)
          for (final remote in checkout.remotes) gitHubKey(remote.url),
      };
      final catalog = repositories.catalog
          .where((repo) => !downloaded.contains(gitHubKey(repo.url)))
          .where((repo) => repo.name.toLowerCase().contains(_query))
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
              if (widget.onLink != null)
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
                  onSelected: (_) => setState(() => _filter = filter),
                ),
            ],
          ),
          SizedBox(height: layout.md),
          if (repositories.refreshing)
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
                shape: _expandedPath == repo.path
                    ? layout.panelShape(BorderSide(color: colors.primary))
                    : null,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ListTile(
                      leading: const WorkspaceItemIcon(Icons.folder_outlined),
                      title: Text(repo.name),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(repo.path, style: workspaceMono),
                          Wrap(
                            spacing: layout.sm,
                            children: [
                              Text(
                                repo.branch ?? 'Detached HEAD',
                                style: workspaceMono,
                              ),
                              if (repo.changedFiles > 0)
                                Text(
                                  '${repo.changedFiles} ${repo.changedFiles == 1 ? 'change' : 'changes'}',
                                  style: TextStyle(color: colors.tertiary),
                                ),
                              if ((repo.ahead ?? 0) > 0)
                                Text('${repo.ahead} outgoing'),
                              if ((repo.behind ?? 0) > 0)
                                Text(
                                  '${repo.behind} incoming',
                                  style: TextStyle(color: colors.primary),
                                ),
                              if (repo.ahead == null) const Text('No upstream'),
                            ],
                          ),
                        ],
                      ),
                      isThreeLine: true,
                      trailing: IconButton(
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
                    ),
                    if (_expandedPath == repo.path)
                      RepositoryActionMenu(
                        checkout: repo,
                        actions: widget.actions,
                        accounts: widget.accounts,
                      ),
                  ],
                ),
              ),
          if (_filter != _Filter.downloaded)
            for (final repo in catalog)
              Card(
                child: ListTile(
                  leading: const WorkspaceItemIcon(Icons.cloud_outlined),
                  title: Text(repo.name),
                  trailing: widget.onCloneUrl == null
                      ? null
                      : OutlinedButton(
                          onPressed: () => widget.onCloneUrl!(repo.url),
                          child: const Text('Clone'),
                        ),
                ),
              ),
          if ((_filter == _Filter.clonable || checkouts.isEmpty) &&
              (_filter == _Filter.downloaded || catalog.isEmpty))
            Padding(
              padding: layout.emptyPadding,
              child: Text(
                _query.isEmpty &&
                        repositories.roots.isEmpty &&
                        _filter != _Filter.clonable
                    ? widget.onLink != null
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
