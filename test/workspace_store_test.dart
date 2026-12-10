import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/data/storage/memory_workspace_storage.dart';
import 'package:git_workspace/data/storage/file_workspace_storage.dart';
import 'package:git_workspace/domains/storage/services/workspace_store.dart';

void main() {
  test('serialized updates survive restart and preserve both writes', () async {
    final root = await Directory.systemTemp.createTemp('workspace-test-');
    addTearDown(() => root.delete(recursive: true));
    final storage = FileWorkspaceStorage(File('${root.path}/state.json'));
    final store = WorkspaceStore(storage);
    await Future.wait([
      store.change((data) => data['theme'] = 'dark'),
      store.change((data) => data['roots'] = ['example']),
    ]);
    final reopened = WorkspaceStore(storage);
    await reopened.load();
    expect(reopened.get<String>('theme'), 'dark');
    final roots = reopened.get<List<dynamic>>('roots')!;
    expect(roots, ['example']);
    roots.clear();
    expect(reopened.get<List<dynamic>>('roots'), ['example']);
  });

  test('failed writes keep prior state and leave the queue usable', () async {
    final storage = _FailingStorage();
    final store = WorkspaceStore(storage);
    await expectLater(
      store.change((data) => data['theme'] = 'dark'),
      throwsStateError,
    );
    expect(store.get<String>('theme'), isNull);
    await store.change((data) => data['theme'] = 'light');
    expect(store.get<String>('theme'), 'light');
  });

  test('unknown file version is rejected', () async {
    final storage = MemoryWorkspaceStorage();
    await storage.write('{"version":2}');
    await expectLater(WorkspaceStore(storage).load(), throwsFormatException);
  });
}

class _FailingStorage extends MemoryWorkspaceStorage {
  bool _first = true;

  @override
  Future<void> write(String data) async {
    if (_first) {
      _first = false;
      throw StateError('Disk is full');
    }
    await super.write(data);
  }
}
