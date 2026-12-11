abstract interface class PreferencesFiles {
  Future<String?> open();
  Future<bool> save(String contents);
}
