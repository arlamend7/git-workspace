import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/data/git/git_cli.dart';

void main() {
  test(
    'GitHub requires explicit browser consent before reading credentials',
    () async {
      final root = await Directory.systemTemp.createTemp('workspace browser ');
      addTearDown(() => root.delete(recursive: true));
      final command = File('${root.path}/git');
      final log = File('${command.path}.log');
      await command.writeAsString(r'''#!/bin/sh
printf '%s|%s|%s\n' "$GCM_NAMESPACE" "$GCM_INTERACTIVE" "$*" >> "$0.log"
# Consume Git's credential request before exiting so the writer cannot hit EPIPE.
cat >/dev/null
case "$*" in
  *"github login"*) test ! -f "$0.cancel" ;;
  *"credential-manager get") printf 'username=fixture\npassword=fixture-value\n\n' ;;
  *"credential-manager erase") exit 0 ;;
  *) exit 2 ;;
esac
''');
      expect((await Process.run('chmod', ['700', command.path])).exitCode, 0);
      final git = GitCli(executable: command.path);
      final result = await git.githubBrowserCredential(
        Uri.https('github.com'),
        '',
        'work',
      );
      expect(result.stdout, contains('password=fixture-value'));
      final calls = await log.readAsLines();
      expect(calls, hasLength(3));
      expect(
        calls.first,
        endsWith('credential-manager github login --browser --force'),
      );
      expect(calls.first, contains('|true|'));
      expect(calls[1], endsWith('credential-manager get'));
      expect(calls[2], endsWith('credential-manager erase'));
      expect(calls.skip(1), everyElement(contains('|false|')));
      final namespaces = calls.map((c) => c.split('|').first).toSet();
      expect(namespaces.single, startsWith('git-workspace-login-work-'));
      expect(calls.join(), isNot(contains('fixture-value')));
      await File('${command.path}.cancel').create();
      final denied = await git.githubBrowserCredential(
        Uri.https('git.example.org:8443'),
        'alice',
        'work',
      );
      expect(denied.exitCode, isNot(0));
      final after = await log.readAsLines();
      expect(after, hasLength(4));
      expect(
        after.last,
        endsWith(
          'github login --url https://git.example.org:8443 --username alice --browser --force',
        ),
      );
      expect(after.last, isNot(startsWith('${namespaces.single}|')));
    },
    skip: Platform.isWindows,
  );
}
