import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/data/accounts/github/github_account_access.dart';
import 'package:git_workspace/data/git/git_cli.dart';
import 'package:git_workspace/domains/accounts/contracts/hosted_account_access.dart';
import 'package:git_workspace/domains/accounts/models/git_account.dart';

const _account = GitAccount(
  id: 'github',
  provider: 'GitHub',
  host: 'github.com',
  label: 'GitHub',
  username: 'developer',
  method: 'System Git',
);

void main() {
  for (final (git, manager, expected) in [
    (false, false, 'Git is unavailable.'),
    (true, false, 'Git Credential Manager is unavailable.'),
  ]) {
    test(expected, () async {
      final cli = _SignInGit(git: git, manager: manager);
      await expectLater(
        GitHubAccountAccess(cli).signIn(_account),
        throwsA(
          isA<HostedAccountFailure>().having(
            (failure) => failure.message,
            'message',
            startsWith(expected),
          ),
        ),
      );
      expect(cli.signIns, 0);
    });
  }

  test(
    'an installed manager that times out reports a sign-in timeout',
    () async {
      final git = _SignInGit(git: true, manager: true);
      await expectLater(
        GitHubAccountAccess(git).signIn(_account),
        throwsA(
          isA<HostedAccountFailure>().having(
            (failure) => failure.message,
            'message',
            startsWith('GitHub sign-in timed out.'),
          ),
        ),
      );
      expect(git.signIns, 1);
    },
  );
}

class _SignInGit extends GitCli {
  _SignInGit({required this.git, required this.manager});

  final bool git;
  final bool manager;
  int signIns = 0;

  @override
  Future<String?> installedVersion() async => git ? 'git version 2.54' : null;

  @override
  Future<String?> credentialManagerVersion() async => manager ? '2.7' : null;

  @override
  Future<String?> credentialStore() async => 'secretservice';

  @override
  Future<bool> signInWithGitHub(String username) async {
    signIns++;
    throw TimeoutException('Test sign-in');
  }
}
