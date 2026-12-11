abstract interface class PreferencesFiles {
  Future<String?> open();
  Future<bool> save(String contents);
}

abstract interface class PreferencesBackups {
  Future<void> backupPreferences(String contents);
  Future<String?> latestPreferencesBackup();
}
