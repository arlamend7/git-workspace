import '../../domains/storage/contracts/workspace_storage.dart';

class MemoryWorkspaceStorage implements WorkspaceStorage {
  String? _data;

  @override
  Future<String?> read() async => _data;

  @override
  Future<void> write(String data) async => _data = data;
}
