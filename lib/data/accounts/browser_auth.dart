import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';

import '../../domains/accounts/contracts/hosted_account_access.dart';
import '../../domains/accounts/models/git_provider.dart';
import '../integrations/desktop_workspace_release.dart';
import 'provider_api.dart';

/// Client IDs are public. A registration is valid only at its exact issuer.
class BrowserAuth {
  BrowserAuth({
    this.launch = openDesktopUrl,
    this.azureLogin,
    this.port = 47821,
    Set<String>? configuredManagers,
    Map<String, String>? clients,
  }) : clients = clients ?? _registrations(),
       configuredManagers =
           configuredManagers ??
           (Platform.environment['GIT_WORKSPACE_GCM_INSTANCES'] ??
                   const String.fromEnvironment('GIT_WORKSPACE_GCM_INSTANCES'))
               .split(',')
               .map((value) => value.trim().replaceFirst(RegExp(r'/+$'), ''))
               .where((value) => value.isNotEmpty)
               .toSet();
  final Set<String> configuredManagers;
  final Future<void> Function(Uri uri) launch;
  final Map<String, String> clients;
  final int port;
  final Future<String> Function()? azureLogin;
  static Map<String, String> _registrations() {
    const built = String.fromEnvironment(
      'GIT_WORKSPACE_OAUTH_CLIENTS',
      defaultValue: '{}',
    );
    try {
      return Map<String, String>.from(
        jsonDecode(
          Platform.environment['GIT_WORKSPACE_OAUTH_CLIENTS'] ?? built,
        ),
      );
    } catch (_) {
      return {};
    }
  }

  String? client(GitProvider provider, Uri? base) {
    if (!{
      GitProvider.gitlab,
      GitProvider.gitlabSelfManaged,
      GitProvider.gitea,
      GitProvider.forgejo,
      GitProvider.codeberg,
      GitProvider.azure,
    }.contains(provider)) {
      return null;
    }
    if (base == null && provider != GitProvider.azure) return null;
    final id =
        clients[provider == GitProvider.azure
                ? 'https://dev.azure.com'
                : base.toString()]
            ?.trim();
    return id == null || id.isEmpty ? null : id;
  }

  static String _encode(List<int> data) =>
      base64Url.encode(data).replaceAll('=', '');
  static String _nonce() {
    final random = Random.secure();
    return _encode(List.generate(32, (_) => random.nextInt(256)));
  }

  Future<String> authorize(
    GitProvider provider,
    Uri? base,
    ApiRequest send,
  ) async {
    final id = client(provider, base);
    if (id == null) {
      throw const HostedAccountFailure(
        'No OAuth application registered for this server.',
      );
    }
    final azure = provider == GitProvider.azure;
    final lab =
        provider == GitProvider.gitlab ||
        provider == GitProvider.gitlabSelfManaged;
    final endpoint = azure
        ? 'https://login.microsoftonline.com/organizations/oauth2/v2.0'
        : lab
        ? '$base/oauth'
        : '$base/login/oauth';
    final state = _nonce(), verifier = _nonce();
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
    final callback = 'http://127.0.0.1:${server.port}/callback';
    final result = Completer<String>();
    try {
      server.listen((request) async {
        final query = request.uri.queryParameters;
        final valid =
            request.method == 'GET' &&
            request.headers.host == '127.0.0.1' &&
            request.uri.path == '/callback' &&
            query['state'] == state &&
            !result.isCompleted;
        final code = query['error'] == null ? query['code'] : null;
        request.response.statusCode = valid ? 200 : 400;
        request.response.headers.set('Cache-Control', 'no-store');
        request.response.write(
          valid
              ? 'Return to Git Workspace to finish signing in.'
              : 'Invalid sign-in request.',
        );
        if (valid && !result.isCompleted) result.complete(code ?? '');
        try {
          await request.response.close();
        } on IOException {
          // A browser may close this tab before consuming the acknowledgement.
        }
      });
      final params = {'client_id': id, 'redirect_uri': callback};
      await launch(
        Uri.parse('$endpoint/authorize').replace(
          queryParameters: {
            ...params,
            'response_type': 'code',
            'state': state,
            'scope': azure
                ? '499b84ac-1321-427f-aa17-267ca6975798/.default'
                : lab
                ? 'read_api read_repository'
                : 'openid profile',
            'code_challenge_method': 'S256',
            'code_challenge': _encode(
              sha256.convert(ascii.encode(verifier)).bytes,
            ),
            if (azure) 'prompt': 'select_account',
          },
        ),
      );
      final code = await result.future.timeout(const Duration(minutes: 3));
      if (code.isEmpty) {
        throw const HostedAccountFailure(
          'Sign-in canceled or permission denied.',
        );
      }
      final response = await send(
        Uri.parse('$endpoint/${lab || azure ? "token" : "access_token"}'),
        {},
        {
          ...params,
          'grant_type': 'authorization_code',
          'code': code,
          'code_verifier': verifier,
        },
      );
      return field(response.body['access_token']);
    } finally {
      await server.close(force: true);
    }
  }
}
