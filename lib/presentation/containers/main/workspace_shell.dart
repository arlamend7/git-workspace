import 'package:material_ui/material_ui.dart';

import '../../../routes/workspace_tab.dart';
import '../../../shared/themes/workspace_theme.dart';

class WorkspaceShell extends StatefulWidget {
  const WorkspaceShell({
    required this.initialTab,
    required this.pages,
    this.onTabSelected,
    super.key,
  });

  final WorkspaceTab initialTab;
  final Map<WorkspaceTab, WidgetBuilder> pages;
  final ValueChanged<WorkspaceTab>? onTabSelected;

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
      onTap: (index) => widget.onTabSelected?.call(WorkspaceTab.values[index]),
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
        toolbarHeight: 0,
        backgroundColor: theme.colorScheme.surfaceContainerLow,
        bottom: segmented
            ? PreferredSize(
                preferredSize: Size.fromHeight(
                  // Tab bar (+2 indicator) + control padding and border + band padding + divider.
                  layout.segmentedTabHeight + layout.sm * 2 + 9,
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: theme.colorScheme.outlineVariant,
                      ),
                    ),
                  ),
                  child: SizedBox(
                    width: double.infinity,
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: layout.lg,
                        vertical: layout.sm,
                      ),
                      child: Center(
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
                    ),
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
}
