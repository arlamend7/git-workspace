import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../domains/accounts/contracts/hosted_account_access.dart';
import '../../domains/accounts/models/authenticated_identity.dart';
import '../../domains/accounts/models/git_account.dart';
import '../../domains/accounts/models/git_provider.dart';
import '../../domains/repositories/models/catalog_repository.dart';
import '../../domains/repositories/models/git_remote.dart';

typedef ApiResult = ({dynamic body, Map<String, String> headers});
typedef ApiRequest = Future<ApiResult> Function(
  Uri uri,
  Map<String, String> headers,
  Map<String, String>? form,
);
typedef Catalog = ({List<CatalogRepository> repositories, bool restricted});

Future<ApiResult> requestJson(
  Uri uri,
  Map<String, String> headers,
  Map<String, String>? form,
) async {
  if (uri.scheme != 'https' || uri.authority.contains('@')) {
    throw const HostedAccountFailure('Invalid provider address.');
  }
  const limit = Duration(seconds: 25);
  final client = HttpClient()..connectionTimeout = limit;
  try {
    final request = await client
        .openUrl(form == null ? 'GET' : 'POST', uri)
        .timeout(limit);
    request.followRedirects = false;
    request.headers.set('User-Agent', 'Git-Workspace');
    request.headers.set('Accept', 'application/json');
    headers.forEach(request.headers.set);
    if (form != null) {
      request.headers.contentType = ContentType(
        'application',
        'x-www-form-urlencoded',
      );
      request.write(Uri(queryParameters: form).query);
    }
    final response = await request.close().timeout(limit);
    final status = response.statusCode;
    final retry = int.tryParse(response.headers.value('retry-after') ?? '');
    if (status == 429 ||
        status == 403 &&
            (retry != null ||
                response.headers.value('x-ratelimit-remaining') == '0')) {
      throw HostedAccountFailure(
        'Provider rate limit reached. Try again later.',
        retryAfter: DateTime.now().add(
          Duration(seconds: (retry ?? 60).clamp(1, 86400)),
        ),
      );
    }
    if (status == 401) {
      throw const HostedAccountFailure(
        'Credential expired or invalid. Reauthenticate this account.',
      );
    }
    if (status == 403 &&
        response.headers.value('x-github-sso')?.startsWith('required') ==
            true) {
      throw const HostedAccountFailure(
        'Authorize this GitHub credential for organization SSO, then refresh.',
      );
    }
    if (status == 403) {
      throw const HostedAccountFailure(
        'Access denied. Check permissions and organization SSO approval.',
        statusCode: 403,
      );
    }
    if (status >= 300 && status < 400) {
      throw const HostedAccountFailure(
        'Provider redirected the request. Check the server address.',
      );
    }
    if (status < 200 || status >= 300) {
      throw HostedAccountFailure(
        'Provider request failed (HTTP $status). Check server address and access.',
        statusCode: status,
      );
    }
    final data = await response
        .fold<List<int>>([], (bytes, chunk) {
          if (bytes.length + chunk.length > 16777216) {
            throw const HostedAccountFailure('Provider page is too large.');
          }
          return bytes..addAll(chunk);
        })
        .timeout(limit);
    final result = <String, String>{};
    response.headers.forEach((k, v) => result[k.toLowerCase()] = v.join(','));
    return (body: jsonDecode(utf8.decode(data)), headers: result);
  } on HostedAccountFailure {
    rethrow;
  } catch (_) {
    throw const HostedAccountFailure(
      'No valid response from the provider. Check connectivity, TLS and server address.',
    );
  } finally {
    client.close(force: true);
  }
}

const invalidResponse = HostedAccountFailure(
  'Provider did not return the expected account or repository data.',
);
String field(dynamic value) {
  if (value is int) return value.toString();
  if (value is! String ||
      value.trim().isEmpty ||
      RegExp(r'[\x00-\x1f\x7f]').hasMatch(value)) {
    throw invalidResponse;
  }
  return value;
}

class ProviderApi {
  ProviderApi(this.account, this.token, this.send);
  final GitAccount account;
  final String token;
  final ApiRequest send;
  GitProvider get provider => account.preset!;
  Uri get base =>
      account.baseUri ??
      (throw const HostedAccountFailure(
        'Enter a valid server or organization.',
      ));
  bool restricted = false;
  String get root => switch (provider) {
    GitProvider.github => 'https://api.github.com',
    GitProvider.githubEnterprise =>
      base.host.endsWith('.ghe.com')
          ? 'https://api.${base.host}'
          : '$base/api/v3',
    GitProvider.azure when account.discoversAzureOrganizations => base.origin,
    GitProvider.azure || GitProvider.azureServer => '$base/_apis',
    GitProvider.gitlab || GitProvider.gitlabSelfManaged => '$base/api/v4',
    GitProvider.bitbucket => 'https://api.bitbucket.org/2.0',
    GitProvider.bitbucketDataCenter => '$base/rest/api/1.0',
    GitProvider.codeberg ||
    GitProvider.gitea ||
    GitProvider.forgejo => '$base/api/v1',
    GitProvider.custom => throw invalidResponse,
  };

  Map<String, String> get headers {
    if (!account.usesBrowser) {
      if (provider.azureFamily) {
        return {
          'Authorization': 'Basic ${base64Encode(utf8.encode(":$token"))}',
        };
      }
      if (provider == GitProvider.gitlab ||
          provider == GitProvider.gitlabSelfManaged) {
        return {'PRIVATE-TOKEN': token};
      }
      if ({
        GitProvider.codeberg,
        GitProvider.gitea,
        GitProvider.forgejo,
      }.contains(provider)) {
        return {'Authorization': 'token $token'};
      }
    }
    return {'Authorization': 'Bearer $token'};
  }

  Future<ApiResult> get(String path) async {
    final uri = Uri.parse('$root$path');
    if (uri.origin != Uri.parse(root).origin ||
        !uri.path.startsWith('${Uri.parse(root).path}/')) {
      throw invalidResponse;
    }
    final result = await send(uri, headers, null);
    restricted |=
        result.headers['x-github-sso']?.contains('partial-results') == true;
    return result;
  }

  Future<AuthenticatedIdentity> _azureProfile() async {
    Future<Map> request(
      String path, [
      Map<String, String> params = const {},
    ]) async {
      final response = await send(
        Uri.https('app.vssps.visualstudio.com', '/_apis/$path', {
          'api-version': '7.1',
          ...params,
        }),
        headers,
        null,
      );
      if (response.body is! Map) throw invalidResponse;
      return response.body as Map;
    }

    final me = await request('profile/profiles/me');
    final id = field(me['id']);
    final members = (await request('accounts', {'memberId': id}))['value'];
    if (members is! List) throw invalidResponse;
    final organizations = <String>{};
    for (final member in members) {
      final name = member is Map ? member['accountName'] : null;
      if (name is! String ||
          !RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9-]*$').hasMatch(name)) {
        restricted = true;
        continue;
      }
      organizations.add(name.toLowerCase());
    }
    if (organizations.isEmpty && account.identity == null) {
      throw const HostedAccountFailure(
        'No Azure DevOps organizations were found. Check the Microsoft account or enter an organization.',
      );
    }
    return AuthenticatedIdentity.user(
      id: id,
      username: field(me['displayName'] ?? me['emailAddress'] ?? id),
      azureOrganizations: List.unmodifiable(organizations.toList()..sort()),
    );
  }

  Future<AuthenticatedIdentity> identity() async {
    if (account.discoversAzureOrganizations) return _azureProfile();
    final res = await get(switch (provider) {
      GitProvider.azure || GitProvider.azureServer => '/connectionData',
      GitProvider.bitbucketDataCenter => '/application-properties',
      _ => '/user',
    });
    if (res.body is! Map) throw invalidResponse;
    final Map body = res.body;
    if (provider == GitProvider.bitbucketDataCenter) {
      final user = field(res.headers['x-ausername']);
      if (user.toLowerCase() == 'anonymous') throw invalidResponse;
      final userRes = await get('/users/${Uri.encodeComponent(user)}');
      return AuthenticatedIdentity.user(
        id: field(userRes.body['id']),
        username: user,
      );
    }
    if (provider.azureFamily) {
      final user = body['authenticatedUser'];
      if (user is! Map ||
          user['isAuthenticated'] == false ||
          user['id'] == '00000000-0000-0000-0000-000000000000') {
        throw invalidResponse;
      }
      return AuthenticatedIdentity.user(
        id: field(user['id']),
        username: field(
          user['providerDisplayName'] ?? user['displayName'] ?? user['id'],
        ),
      );
    }
    return AuthenticatedIdentity.user(
      id: field(body['uuid'] ?? body['id']),
      username: field(
        body['login'] ??
            body['username'] ??
            body['nickname'] ??
            body['display_name'],
      ),
    );
  }

  Stream<Map> pages(String path, {int length = 100}) async* {
    var next = path;
    final seen = <String>{};
    for (var page = 1; page <= 10000; page++) {
      if (!seen.add(next)) throw invalidResponse;
      final result = await get(next);
      final body = result.body;
      final items = body is Map
          ? body[provider.azureFamily ? 'value' : 'values']
          : body;
      if (items is! List) throw invalidResponse;
      for (final item in items) {
        if (item is! Map) throw invalidResponse;
        yield item;
      }
      if (provider.azureFamily) {
        final continuation = result.headers['x-ms-continuationtoken'];
        if (continuation == null || continuation.isEmpty) return;
        next =
            '$path&continuationToken=${Uri.encodeQueryComponent(continuation)}';
      } else if (provider == GitProvider.bitbucketDataCenter) {
        if (body['isLastPage'] == true) return;
        final start = body['nextPageStart'];
        if (start is! int) throw invalidResponse;
        next = '$path&start=$start';
      } else if (provider == GitProvider.bitbucket) {
        if (body['next'] == null) return;
        final link = Uri.parse(field(body['next']));
        if (link.origin != Uri.parse(root).origin ||
            link.userInfo.isNotEmpty ||
            link.path != Uri.parse('$root$path').path ||
            link.hasFragment) {
          throw invalidResponse;
        }
        next = '${path.split("?").first}?${link.query}';
      } else {
        final link = result.headers['link'];
        final more = result.headers['x-next-page'];
        if (items.isEmpty ||
            (more != null
                ? more.isEmpty
                : link != null
                ? !link.contains('rel="next"')
                : items.length < length)) {
          return;
        }
        next = '$path&page=${page + 1}';
      }
    }
    throw invalidResponse;
  }

  // An optional membership can be hidden by scope or policy. Authentication,
  // throttling and server failures must still reach the account's error state.
  Stream<Map> _membershipPages(String path, {int length = 100}) async* {
    try {
      await for (final item in pages(path, length: length)) {
        yield item;
      }
    } on HostedAccountFailure catch (error) {
      if (error.statusCode != 403 && error.statusCode != 404) rethrow;
      restricted = true;
    }
  }

  Stream<Map> repositories() async* {
    if (account.discoversAzureOrganizations) {
      for (final name in account.identity!.azureOrganizations) {
        await for (final repo in _membershipPages(
          '/$name/_apis/git/repositories?api-version=7.1',
        )) {
          final address = repo['remoteUrl'];
          final uri = address is String ? Uri.tryParse(address) : null;
          if (uri == null ||
              uri.pathSegments.isEmpty ||
              uri.pathSegments.first.toLowerCase() != name) {
            restricted = true;
            continue;
          }
          yield repo;
        }
      }
      return;
    }
    final cloud = provider == GitProvider.bitbucket;
    if (cloud ||
        provider == GitProvider.gitea ||
        provider == GitProvider.forgejo ||
        provider == GitProvider.codeberg) {
      if (!cloud) yield* pages('/user/repos?limit=30', length: 30);
      final memberships = cloud
          ? pages('/user/workspaces?pagelen=100')
          : _membershipPages('/user/orgs?limit=30', length: 30);
      final seen = <String>{};
      await for (final row in memberships) {
        final workspace = row['workspace'] ?? row;
        final name = cloud
            ? (workspace is Map ? workspace['slug'] : null)
            : row['username'] ?? row['name'];
        if (name is! String ||
            !RegExp(r'^[a-zA-Z0-9_.-]+$').hasMatch(name) ||
            name == '.' ||
            name == '..') {
          restricted = true;
          continue;
        }
        if (!seen.add(name.toLowerCase())) continue;
        yield* cloud
            ? _membershipPages('/repositories/$name?pagelen=100&role=member')
            : _membershipPages('/orgs/$name/repos?limit=30', length: 30);
      }
      return;
    }
    final path = switch (provider) {
      GitProvider.github || GitProvider.githubEnterprise => '/user/repos?affiliation=owner,collaborator,organization_member&per_page=100',
      GitProvider.gitlab || GitProvider.gitlabSelfManaged =>
        '/projects?membership=true&per_page=100&order_by=id&sort=asc',
      GitProvider.azure || GitProvider.azureServer =>
        '/git/repositories?api-version=${provider == GitProvider.azure ? "7.1" : "6.0"}',
      GitProvider.bitbucketDataCenter =>
        '/repos?permission=REPO_READ&limit=100',
      _ => throw invalidResponse,
    };
    yield* pages(path);
  }

  Future<Catalog> catalog() async {
    final entries = <RemoteIdentity, CatalogRepository>{};
    await for (final item in repositories()) {
      if (item['isDisabled'] == true) continue;
      final links = item['links'];
      final clones = links is Map ? links['clone'] : null;
      String? clone(String name) {
        if (clones is! List) return null;
        for (final link in clones.whereType<Map>()) {
          if (link['name'] == name && link['href'] is String) {
            return link['href'] as String;
          }
        }
        return null;
      }

      final address =
          item['clone_url'] ??
          item['http_url_to_repo'] ??
          item['remoteUrl'] ??
          clone('https') ??
          clone('http');
      if (address is! String ||
          address.trim().isEmpty ||
          RegExp(r'[\x00-\x1f\x7f]').hasMatch(address)) {
        restricted = true;
        continue;
      }
      final https = GitAccount.normalizeRepositoryUrl(address);
      final ssh =
          item['ssh_url'] ??
          item['ssh_url_to_repo'] ??
          item['sshUrl'] ??
          clone('ssh');
      final url =
          account.sshKey != null &&
              ssh is String &&
              identifyRemote(ssh) == identifyRemote(https) &&
              account.matchesGitRemote(ssh)
          ? ssh
          : https;
      final remote = identifyRemote(url);
      if (remote == null ||
          !account.matchesGitRemote(url) ||
          !https.startsWith('https://') ||
          !account.matchesGitRemote(https)) {
        restricted = true;
        continue;
      }
      final label = item['full_name'] ?? item['path_with_namespace'];
      entries[remote] = CatalogRepository(
        label is String &&
                label.trim().isNotEmpty &&
                !RegExp(r'[\x00-\x1f\x7f]').hasMatch(label)
            ? label
            : remote.path,
        url,
        [account.id],
      );
    }
    return (repositories: entries.values.toList(), restricted: restricted);
  }
}
