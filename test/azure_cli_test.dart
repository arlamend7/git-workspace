import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/data/accounts/azure_cli.dart';
import 'package:git_workspace/domains/accounts/contracts/hosted_account_access.dart';

void main() {
  for (final cancel in [false, true]) {
    test('Azure CLI uses a disposable sign-in directory (cancel: $cancel)', () async {
      final root = await Directory.systemTemp.createTemp('workspace cli ');
      addTearDown(() => root.delete(recursive: true));
      final script = File('${root.path}/az');
      final audit = File('${root.path}/audit');
      await script.writeAsString('''#!/bin/sh
set -eu
[ "\$AZURE_CONFIG_DIR" = "\$PWD" ] || [ "\$(cd "\$AZURE_CONFIG_DIR" && pwd -P)" = "\$(pwd -P)" ] || exit 2
printf '%s\\n' "\$AZURE_CONFIG_DIR" "\$*" >> "${audit.path}"
if [ "\$1" = login ]; then
  echo private-message >&2
  exit ${cancel ? 1 : 0}
fi
echo synthetic-token
''');
      await Process.run('chmod', ['700', script.path]);
      final login = AzureCli(script.path).signIn();
      if (cancel) {
        await expectLater(
          login,
          throwsA(
            isA<HostedAccountFailure>().having(
              (e) => e.message,
              'message',
              isNot(contains('private-message')),
            ),
          ),
        );
      } else {
        expect(await login, 'synthetic-token');
      }
      final records = await audit.readAsLines();
      expect(records, hasLength(cancel ? 2 : 4));
      expect(records.first, isNot(Platform.environment['AZURE_CONFIG_DIR']));
      expect(await Directory(records.first).exists(), isFalse);
      const resource = '499b84ac-1321-427f-aa17-267ca6975798';
      expect(
        records[1],
        contains('login --allow-no-subscriptions --scope $resource/.default'),
      );
      if (!cancel) {
        expect(records[2], records.first);
        expect(
          records[3],
          contains(
            'account get-access-token --resource $resource --query accessToken',
          ),
        );
      }
    }, skip: Platform.isWindows);
  }
}
