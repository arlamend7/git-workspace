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
      padding: segmented ? null : EdgeInsets.symmetric(horizontal: layout.sm),
      dividerHeight: segmented ? 0 : null,
      onTap: (index) {
        final tab = WorkspaceTab.values[index];
        if (tab != widget.tab) widget.onSelected(tab);
      },
      tabs: [
        for (final tab in WorkspaceTab.values)
          Tab(
            text: tab.label,
            height: segmented ? layout.segmentedTabHeight : null,
          ),
      ],
    );
    return Scaffold(
      appBar: AppBar(
        title: Row(
          spacing: layout.sm,
          children: [
            Icon(Icons.account_tree_outlined, size: layout.iconSize),
            const Text('Git Workspace'),
          ],
        ),
        bottom: segmented
            ? PreferredSize(
                preferredSize: Size.fromHeight(
                  navigation.preferredSize.height + layout.sm * 3,
                ),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: layout.lg,
                    vertical: layout.sm,
                  ),
                  child: Container(
                    width: layout.segmentedBarWidth,
                    padding: EdgeInsets.all(layout.xs),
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
            : navigation,
      ),
      body: widget.child,
    );
  }
}
