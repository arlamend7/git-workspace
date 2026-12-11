import 'dart:io';

import '../../domains/settings/git_diagnostics.dart';
import '../git/git_cli.dart';
import '../ssh/ssh_environment.dart';

Future<List<GitDiagnostic>> inspectDesktopGit(
  GitCli git, {
  String? directory,
}) async {
  final versions = await Future.wait([
    git.installedVersion(),
    git.credentialManagerVersion(),
  ]);
  final ssh = await SshEnvironmentProbe(git).inspect();
  final store = versions[1] != null ? await git.credentialStore() : null;
  final diagnostics = <GitDiagnostic>[
    (label: 'Git version', value: versions[0] ?? 'Unavailable', origin: null),
    (label: 'Git executable', value: git.resolvedExecutable, origin: null),
    (
      label: 'OpenSSH version',
      value: ssh.version ?? 'Unavailable',
      origin: null,
    ),
    (
      label: 'SSH executable',
      value: ssh.executable ?? 'Unavailable',
      origin: null,
    ),
    (
      label: 'SSH agent',
      value: switch (ssh.agent) {
        SshAgentStatus.available => 'Has loaded identities',
        SshAgentStatus.empty => 'No identities loaded',
        SshAgentStatus.unavailable => 'Unavailable',
      },
      origin: null,
    ),
    (
      label: 'Git Credential Manager',
      value: versions[1] ?? 'Unavailable',
      origin: null,
    ),
    (
      label: 'GCM storage override for GitHub',
      value: switch (store) {
        'keychain' ||
        'wincredman' ||
        'dpapi' ||
        'secretservice' ||
        'gpg' ||
        'cache' ||
        'plaintext' ||
        'none' => store!,
        null => 'No override detected',
        _ => 'Custom value hidden',
      },
      origin: Platform.environment.containsKey('GCM_CREDENTIAL_STORE')
          ? 'Environment'
          : null,
    ),
  ];
  if (versions[0] == null) return diagnostics;
  for (final key in [
    'user.name',
    'user.email',
    'credential.helper',
    'credential.useHttpPath',
    'core.sshCommand',
  ]) {
    final values = await git.inspectConfig(key, directory: directory);
    final visible = key == 'credential.helper'
        ? values
        : [?values.lastOrNull];
    for (final entry in visible) {
      diagnostics.add((
        label: key,
        value: safeGitConfigurationValue(key, entry.value),
        origin: '${entry.scope} · ${entry.origin}',
      ));
    }
    if (visible.isEmpty) {
      diagnostics.add((label: key, value: 'Unset', origin: null));
    }
  }
  for (final variable in [
    'GIT_AUTHOR_NAME',
    'GIT_AUTHOR_EMAIL',
    'GIT_SSH_COMMAND',
  ]) {
    if (Platform.environment.containsKey(variable)) {
      diagnostics.add((
        label: variable,
        value: 'Environment override set',
        origin: null,
      ));
    }
  }
  return diagnostics;
}

String safeGitConfigurationValue(String key, String value) => switch (key) {
  'user.name' || 'user.email' => value,
  'credential.helper' => switch (value) {
    '' => 'Reset helper list',
    'manager' ||
    'manager-core' ||
    'osxkeychain' ||
    'libsecret' ||
    'wincred' ||
    'cache' ||
    'store' => value,
    _ => 'Custom helper (details hidden)',
  },
  'credential.useHttpPath' => switch (value.toLowerCase()) {
    'true' || 'yes' || 'on' || '1' => 'Enabled',
    'false' || 'no' || 'off' || '0' => 'Disabled',
    _ => 'Value hidden',
  },
  _ => 'Configured (details hidden)',
};
