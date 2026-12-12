import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/data/accounts/provider_api.dart';
import 'package:git_workspace/domains/accounts/contracts/hosted_account_access.dart';
import 'package:git_workspace/domains/accounts/models/authenticated_identity.dart';
import 'package:git_workspace/domains/accounts/models/git_provider.dart';

import 'provider_fixtures.dart';

ApiResult page(Object data, [Map<String, String> headers = const {}]) =>
    (body: data, headers: headers);

void main() {
  for (final provider in [
    GitProvider.codeberg,
    GitProvider.gitea,
    GitProvider.forgejo,
  ]) {
    test(
      '${provider.label} adds memberships, paginates and keeps personal repositories',
      () async {
        final a = profile(provider, 'Access Token').withIdentity(
          const AuthenticatedIdentity.user(id: '42', username: 'alice'),
        );
        final root = '${a.baseUri!.path}/api/v1';
        final calls = <String>[];
        final api = ProviderApi(a, secret, (uri, headers, _) async {
          expect(uri.origin, a.baseUri!.origin);
          expect(uri.path, startsWith(root));
          final path = uri.path.substring(root.length);
          calls.add(path);
          final next = uri.queryParameters['page'] == '2';
          Map repo(String name) => {'clone_url': '${a.baseUri}/$name.git'};
          return switch (path) {
            '/user/repos' => page([repo('alice/mine'), repo('team/shared')]),
            '/user/orgs' =>
              next
                  ? page([
                      {'name': 'second'},
                      {'username': 'team'},
                    ])
                  : page(
                      [
                        {'username': 'team'},
                        {'username': '../unsafe'},
                      ],
                      {'link': '<next>; rel="next"'},
                    ),
            '/orgs/team/repos' => page([
              repo('team/shared'),
              repo('team/extra'),
            ]),
            '/orgs/second/repos' => page([repo('second/extra')]),
            _ => throw StateError('unexpected endpoint'),
          };
        });
        final result = await api.catalog();
        expect(result.repositories, hasLength(4));
        expect(calls.where((s) => s == '/orgs/team/repos'), hasLength(1));
        expect(result.restricted, isTrue);
      },
    );

    test(
      '${provider.label} retains personal repositories when organization scope is missing',
      () async {
        final a = profile(provider, 'OAuth').withIdentity(
          const AuthenticatedIdentity.user(id: '42', username: 'alice'),
        );
        final result = await ProviderApi(a, secret, (uri, _, _) async {
          if (uri.path.endsWith('/user/repos')) {
            return page([
              {'clone_url': '${a.baseUri}/alice/test.git'},
            ]);
          }
          throw const HostedAccountFailure('Missing scope', statusCode: 403);
        }).catalog();
        expect(result.repositories, hasLength(1));
        expect(result.restricted, isTrue);
      },
    );
  }

  test('Bitbucket continues after a forbidden workspace, without repeating workspaces', () async {
    final a = profile(GitProvider.bitbucket, 'OAuth').withIdentity(
      const AuthenticatedIdentity.user(id: '42', username: 'alice'),
    );
    var calls = 0;
    final api = ProviderApi(a, secret, (uri, _, _) async {
      if (uri.path.endsWith('/user/workspaces')) {
        return page({
          'values': [
            for (final slug in ['private', 'team', 'team'])
              {
                'workspace': {'slug': slug},
              },
          ],
        });
      }
      if (uri.path.endsWith('/private')) {
        throw const HostedAccountFailure('Forbidden', statusCode: 403);
      }
      calls++;
      return page({
        'values': [
          {'clone_url': 'https://bitbucket.org/team/demo.git'},
        ],
      });
    });
    final result = await api.catalog();
    expect(result.restricted, isTrue);
    expect(result.repositories.single.accountIds, [a.id]);
    expect(calls, 1);
  });

  for (final status in [401, 429, 500]) {
    test(
      'Bitbucket reports HTTP $status instead of returning a successful empty catalog',
      () async {
        final a = profile(GitProvider.bitbucket, 'OAuth');
        final api = ProviderApi(a, secret, (uri, _, _) async {
          if (uri.path.endsWith('/user/workspaces')) {
            return page({
              'values': [
                {'slug': 'team'},
              ],
            });
          }
          throw HostedAccountFailure('provider failure', statusCode: status);
        });
        await expectLater(api.catalog(), throwsA(isA<HostedAccountFailure>()));
      },
    );
  }
}
