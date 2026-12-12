import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/data/git/git_cli.dart';
import 'package:git_workspace/data/git/github_credential_arguments.dart';
import 'package:git_workspace/data/ssh/ssh_command.dart';
import 'package:git_workspace/data/ssh/ssh_environment.dart';
import 'package:git_workspace/domains/accounts/models/git_account.dart';
import 'package:git_workspace/domains/accounts/models/git_credential.dart';
import 'package:git_workspace/domains/repositories/models/git_failure.dart';

GitAccount _ssh({String? keyPath}) => GitAccount(
  id: 'work',
  provider: 'GitHub',
  host: 'github.com',
  label: 'work',
  username: '',
  method: 'Existing SSH identity',
  repositoryUrl: 'git@github.com:owner/repo.git',
  credentialMetadata: [
    if (keyPath != null)
      GitCredential(
        id: 'work',
        method: GitAuthenticationMethod.sshKey,
        transport: GitTransport.ssh,
        reference: keyPath,
        fingerprint: 'SHA256:abc',
      ),
  ],
);

void main() {
  final drive = Platform.isWindows ? 'C:' : '';
  group('SSH command for a saved key', () {
    test('quotes spaces and single quotes and forces the selected key', () {
      expect(
        sshCommandForKey("$drive/home/me/my keys/it's"),
        "ssh -i '$drive"
        r"/home/me/my keys/it'\''s' -o IdentitiesOnly=yes",
      );
    });

    test('rejects relative paths and control characters', () {
      for (final path in [
        '',
        'id_ed25519',
        '/tmp/key\nrm -rf /',
        '/tmp/\x00',
      ]) {
        expect(() => sshCommandForKey(path), throwsA(isA<GitFailure>()));
      }
    });

    test('Git receives core.sshCommand only when a key was saved', () {
      expect(repositoryCredentialArguments(_ssh()), isEmpty);
      expect(repositoryCredentialArguments(_ssh(keyPath: '$drive/keys/work')), [
        '-c',
        "core.sshCommand=ssh -i '$drive/keys/work' -o IdentitiesOnly=yes",
      ]);
    });
  });

  group('SSH key files', () {
    late Directory home;
    late SshEnvironmentProbe probe;

    setUp(() async {
      home = await Directory.systemTemp.createTemp('workspace-ssh-test');
      addTearDown(() => home.delete(recursive: true));
      probe = SshEnvironmentProbe(
        const GitCli(),
        environment: {
          ...Platform.environment,
          'HOME': home.path,
          'USERPROFILE': home.path,
        },
      );
    });

    test('generates, inspects, reads and never overwrites a key', () async {
      final identity = await probe.generateKey(
        fileName: 'id_test',
        comment: 'person@example.com',
      );
      expect(identity.algorithm, 'ED25519');
      expect(identity.fingerprint, startsWith('SHA256:'));
      expect(
        identity.keyPath,
        [home.path, '.ssh', 'id_test'].join(Platform.pathSeparator),
      );

      final inspected = await probe.inspectKey(identity.keyPath!);
      expect(inspected.fingerprint, identity.fingerprint);
      expect(
        await probe.readPublicKey(identity.keyPath!),
        startsWith('ssh-ed25519 '),
      );

      await expectLater(
        probe.generateKey(fileName: 'id_test', comment: 'again'),
        throwsA(isA<GitFailure>()),
      );
    });

    test('rejects unsafe names and files that are not private keys', () async {
      for (final name in ['../escape', 'a/b', '.hidden', '', 'bad name']) {
        await expectLater(
          probe.generateKey(fileName: name, comment: 'x'),
          throwsA(isA<GitFailure>()),
        );
      }
      final plain = File('${home.path}/notes.txt')..writeAsStringSync('hello');
      await expectLater(
        probe.inspectKey(plain.path),
        throwsA(isA<GitFailure>()),
      );
    });
  });
}
