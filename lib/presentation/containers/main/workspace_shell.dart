import 'package:material_ui/material_ui.dart';

import '../../../routes/workspace_tab.dart';
import '../../../shared/themes/workspace_theme.dart';

class WorkspaceShell extends StatefulWidget {
  const WorkspaceShell({
    required this.tab,
    required this.child,
    required this.onSelected,
    super.key,
  });

  final WorkspaceTab tab;
  final Widget child;
  final ValueChanged<WorkspaceTab> onSelected;

  @override
  State<WorkspaceShell> createState() => _WorkspaceShellState();
}

class _WorkspaceShellState extends State<WorkspaceShell>
    with SingleTickerProviderStateMixin {
  late final _tabs = TabController(
    length: WorkspaceTab.values.length,
    initialIndex: widget.tab.index,
    vsync: this,
  );

  @override
  void didUpdateWidget(WorkspaceShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_tabs.index != widget.tab.index) _tabs.index = widget.tab.index;
  }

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
      onTap: (index) {
        final tab = WorkspaceTab.values[index];
        if (tab != widget.tab) widget.onSelected(tab);
      },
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
      body: widget.child,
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
