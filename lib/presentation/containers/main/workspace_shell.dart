import 'package:material_ui/material_ui.dart';

import '../../../routes/workspace_tab.dart';

class WorkspaceShell extends StatelessWidget {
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
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Git Workspace')),
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NavigationBar(
          selectedIndex: tab.index,
          onDestinationSelected: (index) {
            if (index != tab.index) {
              onSelected(WorkspaceTab.values[index]);
            }
          },
          destinations: [
            for (final section in WorkspaceTab.values)
              NavigationDestination(
                icon: Icon(section.icon),
                label: section.label,
              ),
          ],
        ),
        Expanded(child: child),
      ],
    ),
  );
}
