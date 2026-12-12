import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/data/git/git_cli.dart';
import 'package:git_workspace/data/integrations/desktop_workspace_notifications.dart';
import 'package:git_workspace/data/ssh/ssh_executable.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'desktop notifications request permission and send no repository data',
    () async {
      const channel = MethodChannel('net.devcom.gitWorkspace/notifications');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final methods = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.arguments, isNull);
        methods.add(call.method);
        return call.method == 'requestPermission' ? true : null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      const notifications = DesktopWorkspaceNotifications();
      expect(await notifications.requestPermission(), isTrue);
      await notifications.notifyFetchFailure();
      expect(methods, ['requestPermission', 'fetchFailed']);
    },
  );

  test('managed credentials use the desktop store and account namespace', () {
    final store = const {
      'macos': 'keychain',
      'linux': 'secretservice',
      'windows': 'wincredman',
    }[Platform.operatingSystem];
    expect(store, isNotNull);
    expect(GitCli.protectedCredentialOptions('work'), [
      '-c',
      'credential.credentialStore=$store',
      '-c',
      'credential.namespace=git-workspace-work',
    ]);
  });

  test(
    'SSH verification finds the selected installation even with a minimal PATH',
    () async {
      final root = await Directory.systemTemp.createTemp('Git Workspace ');
      addTearDown(() => root.delete(recursive: true));
      final git = File('${root.path}/cmd/git.exe');
      final ssh = File(
        '${root.path}/usr/bin/${Platform.isWindows ? 'ssh.exe' : 'ssh'}',
      );
      await ssh.create(recursive: true);
      final env = {'PATH': Platform.isWindows ? '' : '"${ssh.parent.path}"'};
      final located = await locateSshTool('ssh', git.path, env);
      expect(await FileSystemEntity.identical(located!, ssh.path), isTrue);
      expect(
        await locateSshTool(
          'ssh',
          git.path,
          env,
          override: '${root.path}/missing',
        ),
        isNull,
      );
    },
  );
}
