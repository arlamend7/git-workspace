import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/data/git/git_cli.dart';
import 'package:git_workspace/data/repositories/git/local_clone.dart';
import 'package:git_workspace/domains/repositories/models/clone_request.dart';
import 'package:git_workspace/domains/repositories/models/git_failure.dart';

void main() {
  test(
    'checkout folder handles provider names and rejects encoded separators',
    () {
      for (final (part, expected) in [
        ('My%20Repo', 'My Repo'),
        ('r%C3%A9po', 'répo'),
        ('.github', '.github'),
        ('%2Ftmp', null),
        ('foo%5Cbar', null),
        ('%00name', null),
        ('%2E%2E', null),
        ('COM1.txt', null),
        ('%ZZ', null),
        ('.git', null),
        ('%20', null),
      ]) {
        expect(
          CloneRequest.checkoutName('https://example.org/team/$part.git'),
          expected,
          reason: part,
        );
      }
    },
  );
  test('parses https and SSH sources and rejects embedded secrets and unsafe names', () {
    expect(
      CloneRequest.checkoutName('https://example.invalid/team/tool.git'),
      'tool',
    );
    expect(
      CloneRequest.checkoutName('git@example.invalid:team/tool.git'),
      'tool',
    );
    expect(
      CloneRequest.checkoutName(
        'https://someone:secret@example.invalid/team/tool.git',
      ),
      isNull,
    );
    expect(
      CloneRequest.checkoutName('https://example.invalid/team/CON.git'),
      isNull,
    );
    expect(CloneRequest.checkoutName('ext::command'), isNull);
  });

  test(
    'clones into a spaced path and preserves existing target on a retry',
    () async {
      final root = await Directory.systemTemp.createTemp('workspace-clone-');
      addTearDown(() => root.delete(recursive: true));
      final source = await Directory('${root.path}/source repo').create();
      final destination = await Directory('${root.path}/destination folder')
          .create();
      const git = GitCli();
      await git.require(
        ['init', '-b', 'main'],
        directory: source.path,
        failure: 'Fixture init failed.',
      );
      await git.require(
        [
          '-c',
          'user.email=test@example.invalid',
          '-c',
          'user.name=Test',
          'commit',
          '--allow-empty',
          '--no-gpg-sign',
          '-m',
          'Initial',
        ],
        directory: source.path,
        failure: 'Fixture commit failed.',
      );
      const clone = LocalClone(git, allowLocalSource: true);
      final request = CloneRequest(
        url: source.path,
        destination: destination.path,
      );
      final checkout = await clone(request);
      expect(checkout.branch, 'main');
      await expectLater(clone(request), throwsA(isA<GitFailure>()));
      expect(await Directory(checkout.path).exists(), isTrue);
      expect(await destination.list().length, 1);
    },
  );
}
