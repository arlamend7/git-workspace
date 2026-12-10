enum WorkspaceTab {
  accounts('/accounts', 'Accounts'),
  repositories('/repositories', 'Repositories'),
  settings('/settings', 'Settings');

  const WorkspaceTab(this.path, this.label);

  final String path;
  final String label;
}
