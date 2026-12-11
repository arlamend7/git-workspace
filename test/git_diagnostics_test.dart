import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/data/git/git_cli.dart';
import 'package:git_workspace/data/integrations/desktop_git_diagnostics.dart';

void main() {
  test('diagnostics omit custom helpers and arbitrary SSH commands', () {
    const secret = 'private-value-123';
    expect(
      safeGitConfigurationValue('credential.helper', '!helper --token=$secret'),
      'Custom helper (details hidden)',
    );
    expect(
      safeGitConfigurationValue(
        'core.sshCommand',
        'ssh -o ProxyCommand=$secret',
      ),
      'Configured (details hidden)',
    );
    expect(
      safeGitConfigurationValue('credential.helper', ''),
      'Reset helper list',
    );
    expect(
      safeGitConfigurationValue('credential.helper', 'manager'),
      'manager',
    );
    expect(
      safeGitConfigurationValue('credential.useHttpPath', 'YES'),
      'Enabled',
    );
  });

  test(
    'repository Git config inspection reports the value, origin and scope',
    () async {
      final directory = await Directory.systemTemp.createTemp('gitw-inspect-');
      addTearDown(() => directory.delete(recursive: true));
      const git = GitCli();
      await git.require(['init'], directory: directory.path, failure: 'init');
      await git.require(
        ['config', '--local', 'user.name', 'Inspection Fixture'],
        directory: directory.path,
        failure: 'config',
      );
      final name = (await git.inspectConfig(
        'user.name',
        directory: directory.path,
      )).last;
      expect(name.scope, 'local');
      expect(name.origin, endsWith('.git/config'));
      expect(name.value, 'Inspection Fixture');
      expect(
        (await git.inspectConfig('user.name')).any((entry) => entry == name),
        isFalse,
      );
    },
  );
}
