import 'package:material_ui/material_ui.dart';
import 'package:route_definer/material.dart';

enum WorkspaceTab {
  accounts('/accounts', 'Accounts & Credentials', Icons.key_outlined),
  repositories('/repositories', 'Repositories', Icons.folder_outlined),
  settings('/settings', 'Settings', Icons.settings_outlined);

  const WorkspaceTab(this.path, this.label, this.icon);
  final String path;
  final String label;
  final IconData icon;
}

RouteDefinerRouter buildRoutes(
  Widget Function(BuildContext context, WorkspaceTab tab) buildPage, {
  List<RouteDefiner<dynamic>> dialogs = const [],
}) => createMaterialRouter(
  routes: [
    RouteDefiner<void>.simple(
      path: '/',
      builder: (context) => buildPage(context, WorkspaceTab.accounts),
    ),
    for (final tab in WorkspaceTab.values)
      RouteDefiner<void>.simple(
        path: tab.path,
        builder: (context) => buildPage(context, tab),
      ),
    ...dialogs,
  ],
);
