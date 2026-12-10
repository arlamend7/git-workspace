abstract interface class WorkspaceStorage {
  Future<String?> read();
  Future<void> write(String data);
}
