abstract interface class WorkspaceNotifications {
  Future<bool> requestPermission();
  Future<void> notifyFetchFailure();
}
