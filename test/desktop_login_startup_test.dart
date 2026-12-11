import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/data/startup/linux_login_startup.dart';
import 'package:git_workspace/data/startup/windows_login_startup.dart';
import 'package:git_workspace/domains/settings/login_startup.dart';

void main() {
  test(
    'Linux registers only its own entry, with conservative path escaping',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'git-workspace-login-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final binary = await File('${directory.path}/Git Workspace %20').create();
      final service = LinuxLoginStartup.forEnvironment({
        'XDG_CONFIG_HOME': directory.path,
      }, binary.path)!;
      expect(await service.status(), LoginStartupStatus.disabled);
      expect(await service.entry.parent.exists(), isFalse);
      expect(await service.change(true), LoginStartupStatus.enabled);
      final contents = await service.entry.readAsString();
      expect(contents, contains('Exec="${directory.path}/Git Workspace %%20"'));
      expect(await service.change(true), LoginStartupStatus.enabled);
      final other = await File('${service.entry.parent.path}/other.desktop')
          .create();
      expect(await service.change(false), LoginStartupStatus.disabled);
      expect(await other.exists(), isTrue);

      await service.entry.writeAsString('[Desktop Entry]\nName=External\n');
      expect(await service.status(), LoginStartupStatus.unavailable);
      await expectLater(
        service.change(false),
        throwsA(isA<FileSystemException>()),
      );
      expect(await service.entry.readAsString(), contains('Name=External'));
    },
    skip: Platform.isWindows,
  );

  test('Windows preserves spaces in the command and checks actual registry results', () async {
    const path = r'C:\Program Files\Git Workspace\git_workspace.exe';
    final actions = <String>[];
    String? registered;
    final service = WindowsLoginStartup(
      path,
      run: (action, command) async {
        actions.add(action);
        expect(command, '"$path"');
        if (action == 'enable') registered = command;
        if (action == 'disable') registered = null;
        return registered == command ? 'enabled' : 'disabled';
      },
    );
    expect(await service.status(), LoginStartupStatus.disabled);
    expect(actions, ['status']);
    expect(await service.change(true), LoginStartupStatus.enabled);
    expect(await service.change(false), LoginStartupStatus.disabled);
    expect(actions, ['status', 'enable', 'disable']);
  });
}
