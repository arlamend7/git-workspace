import 'package:material_ui/material_ui.dart';

import '../../../routes/workspace_tab.dart';
import '../../../shared/themes/workspace_theme.dart';

class WorkspaceShell extends StatefulWidget {
  const WorkspaceShell({
    required this.initialTab,
    required this.pages,
    super.key,
  });

  final WorkspaceTab initialTab;
  final Map<WorkspaceTab, WidgetBuilder> pages;

  @override
  State<WorkspaceShell> createState() => _WorkspaceShellState();
}

class _WorkspaceShellState extends State<WorkspaceShell>
    with SingleTickerProviderStateMixin {
  final _visited = <WorkspaceTab>{};
  late final _tabs = TabController(
    length: WorkspaceTab.values.length,
    initialIndex: widget.initialTab.index,
    vsync: this,
  );

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final layout = WorkspaceLayout.of(context);
    final theme = Theme.of(context);
    final segmented = theme.platform == TargetPlatform.macOS;
    final navigation = TabBar(
      controller: _tabs,
      isScrollable: !segmented,
      padding: segmented ? null : EdgeInsets.symmetric(horizontal: layout.md),
      dividerHeight: segmented ? 0 : null,
      tabs: [
        for (final tab in WorkspaceTab.values)
          Tab(
            text: tab.label,
            height: segmented ? layout.segmentedTabHeight : 38,
          ),
      ],
    );
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        centerTitle: segmented,
        toolbarHeight: segmented ? layout.toolbarHeight : 40,
        backgroundColor: theme.colorScheme.surfaceContainerLow,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: layout.sm,
          children: [
            Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                color: theme.colorScheme.primary,
                borderRadius: BorderRadius.circular(layout.xs),
              ),
              child: Icon(
                Icons.account_tree_outlined,
                size: 13,
                color: theme.colorScheme.onPrimary,
              ),
            ),
            Text(
              'Git Workspace',
              style: workspaceType(14, 20, 600, heading: true),
            ),
            if (!segmented) _localBadge(theme),
          ],
        ),
        actions: [
          if (segmented)
            Padding(
              padding: EdgeInsets.only(right: layout.md),
              child: Center(child: _localBadge(theme)),
            ),
        ],
        bottom: segmented
            ? PreferredSize(
                preferredSize: Size.fromHeight(
                  navigation.preferredSize.height + layout.sm * 2 + 4,
                ),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: layout.lg,
                    vertical: layout.sm,
                  ),
                  child: Container(
                    width: layout.segmentedBarWidth,
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainer,
                      borderRadius: BorderRadius.circular(layout.sm),
                      border: Border.all(
                        color: theme.colorScheme.outlineVariant,
                      ),
                    ),
                    child: navigation,
                  ),
                ),
              )
            : PreferredSize(
                preferredSize: navigation.preferredSize,
                child: ColoredBox(
                  color: theme.colorScheme.surfaceContainerLowest,
                  child: navigation,
                ),
              ),
      ),
      body: ListenableBuilder(
        listenable: _tabs,
        builder: (context, _) {
          final selected = WorkspaceTab.values[_tabs.index];
          _visited.add(selected);
          return IndexedStack(
            index: _tabs.index,
            sizing: StackFit.expand,
            children: [
              for (final tab in WorkspaceTab.values)
                if (_visited.contains(tab))
                  TickerMode(
                    enabled: tab == selected,
                    child: ExcludeFocus(
                      excluding: tab != selected,
                      child: Offstage(
                        offstage: tab != selected,
                        child: Builder(builder: widget.pages[tab]!),
                      ),
                    ),
                  )
                else
                  const SizedBox.shrink(),
            ],
          );
        },
      ),
    );
  }

  Widget _localBadge(ThemeData theme) => DecoratedBox(
    decoration: BoxDecoration(
      color: theme.colorScheme.surfaceContainer,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: Text(
        'Local',
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    ),
  );
}
