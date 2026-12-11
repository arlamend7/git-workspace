import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/data/git/git_cli.dart';
import 'package:git_workspace/data/integrations/desktop_setup_tools.dart';
import 'package:git_workspace/data/ssh/ssh_environment.dart';
import 'package:git_workspace/features/setup/setup_tools.dart';

void main() {
  test(
    'desktop setup probes Git and exposes the native installer actions',
    () async {
      final tools = DesktopSetupTools(const GitCli());
      final result = await tools.check();
      expect(result[SetupTool.git], startsWith('git version '));
      expect(result.containsKey(SetupTool.manager), isTrue);
      expect(result.containsKey(SetupTool.ssh), isTrue);
      expect(result.containsKey(SetupTool.credentialStore), Platform.isLinux);
      expect(tools.canInstall(SetupTool.git), isTrue);
      expect(tools.canInstall(SetupTool.credentialStore), Platform.isLinux);
    },
  );

  test(
    'an explicitly configured SSH binary is probed without splitting its path',
    () async {
      final temp = await Directory.systemTemp.createTemp('workspace ssh test ');
      addTearDown(() => temp.delete(recursive: true));
      final executable = File('${temp.path}/ssh fixture');
      await executable.writeAsString(r'''#!/bin/sh
case "$1" in
  -V) printf '%s\n' 'OpenSSH_workspace fixture' >&2 ;;
  -Q) printf '%s\n' 'ssh-ed25519' 'ssh-rsa' ;;
esac
''');
      final agent = File('${temp.path}/ssh-add');
      await agent.writeAsString('#!/bin/sh\nexit 2\n');
      final result = await Process.run('chmod', [
        '700',
        executable.path,
        agent.path,
      ]);
      expect(result.exitCode, 0);
      final directory = await Directory('${temp.path}/.ssh').create();
      await File('${directory.path}/config').create();
      final environment = {
        'PATH': temp.path,
        'HOME': temp.path,
        'GIT_SSH': executable.path,
      };
      final state = await SshEnvironmentProbe(
        const _WithoutGitConfig(),
        environment: environment,
      ).inspect();
      expect(state.executable, executable.path);
      expect(state.version, 'OpenSSH_workspace fixture');
      expect(state.agent, SshAgentStatus.unavailable);
      expect(state.keyTypes, {'ssh-ed25519', 'ssh-rsa'});
      expect(state.directory, directory.path);
      expect(state.hasConfig, isTrue);
      expect(state.usesCustomGitCommand, isFalse);

      environment['GIT_SSH'] = '${temp.path}/missing-ssh';
      final missing = await SshEnvironmentProbe(
        const _WithoutGitConfig(),
        environment: environment,
      ).inspect();
      expect(missing.executable, isNull);
      expect(missing.version, isNull);

      environment['GIT_SSH_COMMAND'] = 'custom-command-from-user-config';
      final custom = await SshEnvironmentProbe(
        const _WithoutGitConfig(),
        environment: environment,
      ).inspect();
      expect(custom.usesCustomGitCommand, isTrue);
    },
    skip: Platform.isWindows,
  );
}

class _WithoutGitConfig extends GitCli {
  const _WithoutGitConfig();

  @override
  Future<ProcessResult> run(List<String> args, {String? directory}) async =>
      ProcessResult(0, 1, '', '');
}
