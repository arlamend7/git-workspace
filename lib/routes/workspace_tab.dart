import 'package:material_ui/material_ui.dart';

enum WorkspaceTab {
  accounts('/accounts', 'Accounts & Credentials', Icons.key_outlined),
  repositories('/repositories', 'Repositories', Icons.folder_outlined),
  settings('/settings', 'Settings', Icons.settings_outlined);

  const WorkspaceTab(this.path, this.label, this.icon);
  final String path;
  final String label;
  final IconData icon;
}
