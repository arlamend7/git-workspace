import 'package:material_ui/material_ui.dart';

import '../../../../domains/accounts/contracts/hosted_account_access.dart';
import '../../../../domains/accounts/models/authenticated_identity.dart';
import '../../../../domains/accounts/models/git_account.dart';
import '../../../../domains/accounts/models/git_credential.dart';
import '../../../../domains/accounts/models/git_provider.dart';
import '../../../../domains/accounts/models/ssh_identity.dart';
import '../../../../shared/themes/workspace_theme.dart';
import '../../../../shared/widgets/workspace_dropdown.dart';
import 'account_editor.dart';

class AccountEditorState extends State<AccountEditor> {
  final _form = GlobalKey<FormState>();
  late final _instance = TextEditingController(
    text:
        widget.account?.instanceUrl ??
        (_preset?.requiresInstance != false && widget.account != null
            ? 'https://${widget.account!.host}'
            : ''),
  );
  final _token = TextEditingController();
  late final _repository = TextEditingController(
    text: widget.account?.repositoryUrl,
  );
  late final _username = TextEditingController(
    text: widget.account?.username ?? '',
  );
  late String _provider = widget.account?.provider ?? 'GitHub';
  late String _method =
      widget.account?.method ??
      (_managedTokens == null ? 'System Git' : 'Access Token');

  ManagedTokenAccess? get _managedTokens =>
      widget.hostedAccess is ManagedTokenAccess
      ? widget.hostedAccess as ManagedTokenAccess
      : null;
  bool _saving = false;
  bool _signingIn = false;
  bool get _busy => _saving || _signingIn;
  bool _signedIn = false;
  AuthenticatedIdentity? _verifiedIdentity;
  Future<List<SshIdentity>>? _sshIdentities;

  AccountIdentityAccess? get _identityAccess => switch (widget.hostedAccess) {
    final AccountIdentityAccess access => access,
    _ => null,
  };
  bool? _asDefault;

  GitProvider? get _preset => GitProvider.find(_provider);

  Uri? get _instanceUri {
    if (_preset?.requiresInstance == false) return null;
    final value = Uri.tryParse(_instance.text.trim());
    if (value == null ||
        value.scheme != 'https' ||
        value.host.isEmpty ||
        value.authority.contains('@') ||
        value.hasQuery ||
        value.hasFragment) {
      return null;
    }
    return value;
  }

  String get _host => _preset?.requiresInstance == false
      ? _preset!.defaultHost
      : _instanceUri?.host ?? '';

  bool get _showUsername =>
      _method != 'Access Token' || _identityAccess == null;

  bool get _isSavedDefault {
    final account = widget.account;
    return account != null &&
        widget.accounts.defaultForHost(_draft.host)?.id == account.id;
  }

  late final _id =
      widget.account?.id ?? DateTime.now().microsecondsSinceEpoch.toString();

  GitAccount? get _existingIdentity {
    final account = widget.account;
    return account != null &&
            account.provider == _provider &&
            account.host.toLowerCase() == _host &&
            account.username == _username.text.trim()
        ? account
        : null;
  }

  GitAccount get _draft => _account(_signedIn ? _verifiedIdentity : null);

  GitAccount _account(AuthenticatedIdentity? identity) => GitAccount(
    id: _id,
    provider: _provider,
    host: _host,
    instanceUrl: _instanceUri?.toString(),
    label: widget.account?.legacyLabel ?? _username.text.trim(),
    username: _showUsername || _existingIdentity?.usesAccessToken == true
        ? _username.text.trim()
        : '',
    method: _method,
    identity: identity ?? _existingIdentity?.identity,
    credentialMetadata: _existingIdentity?.credentialMetadata ?? const [],
    repositoryUrl:
        _repository.text.trim().isEmpty ||
            (_preset?.accountCatalog == true &&
                _method != 'Existing SSH identity')
        ? null
        : _method == 'Existing SSH identity'
        ? _repository.text.trim()
        : GitAccount.normalizeRepositoryUrl(_repository.text),
  );
  String? _error;

  @override
  void dispose() {
    _instance.dispose();
    _token.dispose();
    _repository.dispose();
    _username.dispose();
    super.dispose();
  }

  String? _required(String? value) =>
      value == null || value.trim().isEmpty ? 'This field is required.' : null;

  String? _validateInstance(String? _) => _instanceUri == null
      ? 'Enter an HTTPS instance URL without credentials, a query, or a fragment.'
      : null;

  String? _validateRepository(String? _) {
    final account = _draft;
    final url = account.repositoryUrl;
    if (url == null || account.acceptsRepository(url)) return null;
    return account.usesSsh
        ? 'Enter an SSH clone URL for this provider.'
        : 'Enter an HTTPS clone URL for this provider without a password or token.';
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) {
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    var account = _draft;
    var wroteToken = false;
    try {
      if (account.usesAccessToken && _token.text.trim().isNotEmpty) {
        final identityAccess = _identityAccess;
        if (identityAccess == null) {
          await _managedTokens!.storeToken(account, _token.text.trim());
        } else {
          final identity = await identityAccess.storeTokenAndIdentify(
            account,
            _token.text.trim(),
          );
          if (identity != null) account = account.withIdentity(identity);
        }
        wroteToken = true;
      }
      try {
        await widget.accounts.save(
          account,
          asDefault:
              !account.usesSsh && widget.hostedAccess?.supports(account) == true
              ? _asDefault
              : false,
        );
      } catch (_) {
        final previous = widget.account;
        final replacesExistingToken =
            previous?.usesAccessToken == true &&
            previous!.host == account.host &&
            previous.username.toLowerCase() == account.username.toLowerCase();
        if (wroteToken && !replacesExistingToken) {
          try {
            await _managedTokens!.removeToken(account);
          } catch (_) {
            throw const HostedAccountFailure(
              'Could not save the account or remove its new token from the OS credential store.',
            );
          }
        }
        rethrow;
      }
      if (widget.account case final old?
          when old.usesAccessToken &&
              (!account.usesAccessToken ||
                  old.username.toLowerCase() !=
                      account.username.toLowerCase())) {
        try {
          await _managedTokens?.removeToken(old);
        } on HostedAccountFailure catch (_) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'Profile saved. The previous token could not be removed from the OS credential store.',
                ),
              ),
            );
          }
        }
      }
      widget.onSaved?.call();
      if (mounted) Navigator.of(context).pop();
    } on HostedAccountFailure catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on StateError catch (error) {
      if (mounted) setState(() => _error = error.message.toString());
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Could not save the account. Check workspace storage and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _signIn({bool verifyOnly = false}) async {
    final access = widget.hostedAccess;
    final account = _draft;
    if (access == null ||
        !(verifyOnly
            ? access.supports(account)
            : access.canStartSignIn(account))) {
      return;
    }
    if (!_form.currentState!.validate()) return;
    if (account.usesGitHubHttps && account.username.isEmpty) {
      setState(() => _error = 'Enter your username before signing in.');
      return;
    }
    setState(() {
      _signingIn = true;
      _signedIn = false;
      _verifiedIdentity = null;
      _error = null;
    });
    try {
      final identityAccess = _identityAccess;
      AuthenticatedIdentity? identity;
      if (identityAccess == null) {
        await (verifyOnly ? access.verify(account) : access.signIn(account));
      } else {
        identity = await identityAccess.authenticateIdentity(
          account,
          interactive: !verifyOnly,
        );
      }
      if (mounted) {
        setState(() {
          _verifiedIdentity = identity;
          _signedIn = true;
        });
      }
    } on HostedAccountFailure catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Could not start sign-in. Check Git and Git Credential Manager.',
        );
      }
    } finally {
      if (mounted) setState(() => _signingIn = false);
    }
  }

  Widget _sshIdentityList(SshIdentityAccess access, GitProvider? provider) {
    final layout = WorkspaceLayout.of(context);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: layout.xs,
      children: [
        OutlinedButton.icon(
          onPressed: _busy || _sshIdentities != null
              ? null
              : () => setState(() {
                  _sshIdentities = access.discoverSshIdentities();
                }),
          icon: const Icon(Icons.key_outlined),
          label: const Text('Find SSH keys'),
        ),
        if (_sshIdentities case final discovery?)
          FutureBuilder<List<SshIdentity>>(
            future: discovery,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const LinearProgressIndicator();
              }
              if (snapshot.hasError) {
                final error = snapshot.error;
                return Text(
                  error is HostedAccountFailure
                      ? error.message
                      : 'Could not inspect SSH identities.',
                  style: TextStyle(color: theme.colorScheme.error),
                );
              }
              final rsaOnly =
                  provider == GitProvider.azure ||
                  provider == GitProvider.azureServer;
              final identities = snapshot.data!.where(
                (identity) => !rsaOnly || identity.algorithm == 'RSA',
              );
              if (identities.isEmpty) {
                return const Text('No compatible SSH keys found.');
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: layout.xs,
                children: [
                  for (final identity in identities)
                    Text(
                      '${identity.algorithm} · ${identity.fingerprint} · '
                      '${identity.keyPath == null ? 'SSH agent' : 'Key file'}'
                      '${identity.comment.isEmpty ? '' : ' · ${identity.comment}'}',
                      style: theme.textTheme.bodySmall,
                    ),
                ],
              );
            },
          ),
      ],
    );
  }

  static const _fallbackMethods = [
    GitAuthenticationMethod.systemGit,
    GitAuthenticationMethod.sshKey,
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final layout = WorkspaceLayout.of(context);
    Widget labeled(String name, Widget control) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: layout.xs,
      children: [
        Text(name, style: theme.textTheme.labelLarge),
        Semantics(label: name, child: control),
      ],
    );
    final title = widget.account == null ? 'Add credential' : 'Edit credential';
    final provider = WorkspaceDropdown<String>(
      value: _provider,
      options: {
        for (final preset in GitProvider.values) preset.label: preset.label,
        if (GitProvider.find(_provider) == null) _provider: _provider,
      },
      onChanged: _busy
          ? null
          : (value) {
              if (value == null) return;
              setState(() {
                _provider = value;
                _asDefault = null;
                _signedIn = false;
                final preset = GitProvider.find(value);
                _sshIdentities = null;
                _instance.clear();
                _username.clear();
                _repository.clear();
                final methods =
                    preset?.authenticationMethods(
                      managedTokenStorage: _managedTokens != null,
                    ) ??
                    _fallbackMethods;
                if (!methods.any((method) => method.legacyValue == _method)) {
                  _method = GitAuthenticationMethod.systemGit.legacyValue;
                }
                _token.clear();
              });
            },
    );
    final instance = TextFormField(
      controller: _instance,
      enabled: !_busy,
      style: workspaceMono,
      decoration: const InputDecoration(hintText: 'https://git.example.com'),
      validator: _validateInstance,
      onChanged: (_) => setState(() {
        _signedIn = false;
        _asDefault = null;
      }),
    );
    final draft = _draft;
    final methods =
        draft.preset?.authenticationMethods(
          managedTokenStorage: _managedTokens != null,
        ) ??
        _fallbackMethods;
    final canProbeRepository =
        widget.hostedAccess is RepositoryAccountConnection;
    final username = TextFormField(
      controller: _username,
      enabled: !_busy,
      style: workspaceMono,
      decoration: const InputDecoration(),
      onChanged: (_) => setState(() => _signedIn = false),
      validator: (value) {
        if (!_draft.usesGitHubHttps) return null;
        final required = _required(value);
        if (required != null) return required;
        if (!_draft.hasValidGitHubUsername) {
          return 'Enter a valid GitHub.com username.';
        }
        return null;
      },
    );
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        title: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title),
                  Text(
                    _draft.usesAccessToken
                        ? 'Access tokens are saved in your OS credential store.'
                        : 'Profile settings are saved on this device.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Close dialog',
              onPressed: _busy ? null : () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close),
            ),
          ],
        ),
        scrollable: true,
        content: SizedBox(
          width: layout.formWidth,
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: layout.md,
              children: [
                labeled('Provider', provider),
                if (_preset?.requiresInstance != false)
                  labeled('Instance URL', instance),
                Text(
                  'Authentication method',
                  style: theme.textTheme.labelMedium,
                ),
                SegmentedButton<String>(
                  showSelectedIcon: false,
                  expandedInsets: EdgeInsets.zero,
                  style: SegmentedButton.styleFrom(
                    backgroundColor: theme.colorScheme.surfaceContainerHighest,
                    selectedBackgroundColor: theme.colorScheme.surface,
                    selectedForegroundColor: theme.colorScheme.primary,
                    side: BorderSide.none,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(layout.sm),
                    ),
                  ),
                  segments: [
                    for (final method in methods)
                      ButtonSegment(
                        value: method.legacyValue,
                        label: Text(method.label),
                      ),
                  ],
                  selected: {_method},
                  onSelectionChanged: _busy
                      ? null
                      : (selection) {
                          setState(() {
                            _method = selection.single;
                            _token.clear();
                            _repository.clear();
                            _sshIdentities = null;
                            _asDefault = null;
                            _signedIn = false;
                          });
                        },
                ),
                if (widget.hostedAccess case final SshIdentityAccess access
                    when draft.usesSsh)
                  _sshIdentityList(access, draft.preset),
                if (_showUsername)
                  labeled(
                    draft.usesGitHubHttps ? 'Username' : 'Username (optional)',
                    username,
                  ),
                if (draft.requiresRepository && canProbeRepository)
                  labeled(
                    'Repository URL for testing (optional)',
                    TextFormField(
                      controller: _repository,
                      enabled: !_busy,
                      style: workspaceMono,
                      decoration: InputDecoration(
                        hintText: draft.usesSsh
                            ? 'git@host:owner/repository.git'
                            : 'https://host/owner/repository.git',
                      ),
                      onChanged: (_) => setState(() {
                        _signedIn = false;
                        _asDefault = null;
                      }),
                      validator: _validateRepository,
                    ),
                  ),
                if (_draft.usesAccessToken)
                  labeled(
                    'Personal access token',
                    TextFormField(
                      controller: _token,
                      obscureText: true,
                      enableSuggestions: false,
                      autocorrect: false,
                      enabled: !_busy,
                      decoration: const InputDecoration(),
                      validator: (value) {
                        if (_managedTokens == null || !_draft.usesGitHubHttps) {
                          return 'Access token storage is available for GitHub.com.';
                        }
                        final existing = widget.account;
                        if (existing?.usesAccessToken == true &&
                            (!_showUsername ||
                                existing!.username.toLowerCase() ==
                                    _draft.username.toLowerCase()) &&
                            existing!.host == _draft.host) {
                          return null;
                        }
                        return _required(value);
                      },
                    ),
                  )
                else
                  Text(
                    _method == 'System Git'
                        ? (draft.usesGitHubHttps
                              ? 'Sign in with GitHub in your browser to find the repositories your account can access.'
                              : 'Uses credentials configured in system Git. Enter a repository URL if you want to test access.')
                        : 'Uses keys from your SSH configuration and agent.',
                    style: theme.textTheme.bodySmall,
                  ),
                if (widget.hostedAccess?.canStartSignIn(draft) == true)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: OutlinedButton.icon(
                      onPressed: _busy || _signedIn ? null : _signIn,
                      icon: Icon(_signedIn ? Icons.check : Icons.open_in_new),
                      label: Text(
                        _signedIn
                            ? (draft.usesGitHubHttps
                                  ? 'GitHub account verified'
                                  : 'Repository reachable')
                            : _signingIn
                            ? 'Signing in…'
                            : 'Sign in with ${draft.provider}',
                      ),
                    ),
                  ),
                if (draft.hasRepositoryConnection &&
                    canProbeRepository &&
                    widget.hostedAccess?.canStartSignIn(draft) != true)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: OutlinedButton.icon(
                      onPressed: _busy || _signedIn
                          ? null
                          : () => _signIn(verifyOnly: true),
                      icon: Icon(
                        _signedIn ? Icons.check : Icons.verified_user_outlined,
                      ),
                      label: Text(
                        _signedIn
                            ? 'Repository reachable'
                            : _signingIn
                            ? 'Testing…'
                            : 'Test connection',
                      ),
                    ),
                  ),
                if (_verifiedIdentity case final identity? when _signedIn)
                  Text(
                    'Verified as ${identity.username ?? identity.displayName ?? identity.id}',
                  ),
                if (!draft.usesSsh &&
                    (widget.hostedAccess?.supports(draft) ?? false))
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: const Text(
                      'Set as default for this host in Git Workspace',
                    ),
                    value: _asDefault ?? _isSavedDefault,
                    onChanged: _busy
                        ? null
                        : (enabled) => setState(() => _asDefault = enabled),
                  ),
                if (_error case final error?)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      error,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          OutlinedButton(
            onPressed: _busy ? null : () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: _busy ? null : _save,
            child: WorkspaceBusyLabel(
              widget.account != null
                  ? 'Save changes'
                  : draft.usesAccessToken
                  ? 'Verify and connect'
                  : 'Add credential',
              'Saving…',
              busy: _saving,
            ),
          ),
        ],
      ),
    );
  }
}
