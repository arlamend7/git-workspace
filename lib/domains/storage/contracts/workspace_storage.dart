abstract interface class WorkspaceStorage {
  Future<String?> read();
  Future<void> write(String data);
}

abstract interface class LocalWorkspaceStorage implements WorkspaceStorage {
  String get workspaceDirectory;
}
