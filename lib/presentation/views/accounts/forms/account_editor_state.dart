import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domains/accounts/contracts/hosted_account_access.dart';
import '../../../../domains/accounts/models/authenticated_identity.dart';
import '../../../../domains/accounts/models/git_account.dart';
import '../../../../domains/repositories/models/clone_request.dart';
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
      (_capabilities != null || _managedTokens == null
          ? 'OAuth'
          : 'Access Token');

  ManagedTokenAccess? get _managedTokens =>
      widget.hostedAccess is ManagedTokenAccess
      ? widget.hostedAccess as ManagedTokenAccess
      : null;
  bool _reveal = false;
  bool _saving = false;
  bool _signingIn = false;
  bool get _busy => _saving || _signingIn;
  bool _signedIn = false;
  late bool _showTestRepository = widget.account?.repositoryUrl != null;
  AuthenticatedIdentity? _verifiedIdentity;
  Future<List<SshIdentity>>? _sshIdentities;
  late SshIdentity? _selectedKey = _savedKey(widget.account);
  String? _publicKey;
  String? _keyError;
  bool _keyBusy = false;
  bool _generating = false;
  final _keyName = TextEditingController();
  final _keyComment = TextEditingController();

  static GitCredential? _sshCredential(GitAccount? account) => account
      ?.credentials
      .where((credential) => credential.transport == GitTransport.ssh)
      .firstOrNull;

  static SshIdentity? _savedKey(GitAccount? account) {
    final credential = _sshCredential(account);
    final path = credential?.reference;
    if (path == null) return null;
    return SshIdentity(
      fingerprint: credential?.fingerprint ?? '',
      algorithm: '',
      comment: '',
      keyPath: path,
    );
  }

  void _resetKey() {
    _sshIdentities = null;
    _selectedKey = null;
    _publicKey = null;
    _keyError = null;
    _generating = false;
    _keyName.clear();
    _keyComment.clear();
  }

  bool get _rsaOnly =>
      _preset == GitProvider.azure || _preset == GitProvider.azureServer;

  AccountIdentityAccess? get _identityAccess => switch (widget.hostedAccess) {
    final AccountIdentityAccess access => access,
    _ => null,
  };

  GitProvider? get _preset => GitProvider.find(_provider);

  BrowserCapabilities? get _capabilities => switch (widget.hostedAccess) {
    final BrowserCapabilities b => b,
    _ => null,
  };
  late final _managerAvailable = _capabilities?.hasCredentialManager();

  bool get _organization =>
      _preset == GitProvider.azure &&
      _method != 'Existing SSH identity' &&
      _method != 'System Git';
  bool get _server =>
      _preset?.requiresInstance == true && _preset != GitProvider.custom;
  bool get _custom => _preset == GitProvider.custom;
  Uri? get _instanceUri =>
      _server || _organization ? _preset?.instance(_instance.text) : null;
  List<String> _organizations = [];
  bool _manualOrg = false;
  bool get _findOrg =>
      _organization &&
      _method == 'OAuth' &&
      _capabilities?.canDiscoverOrganizations == true &&
      !_manualOrg &&
      _organizations.isEmpty &&
      widget.account == null;
  Future<void> _connect() async {
    if (_busy || _keyBusy) return;
    if (_organization && _organizations.isNotEmpty && _instanceUri == null) {
      setState(() => _error = 'Choose an organization.');
      return;
    }
    if (_findOrg) {
      setState(() {
        _signingIn = true;
        _error = null;
      });
      try {
        final orgs = await _capabilities!.organizations(_id);
        if (!mounted) return;
        setState(() {
          _organizations = orgs;
          if (orgs.isEmpty) _manualOrg = true;
          if (orgs.length == 1) _instance.text = orgs.single;
        });
        if (orgs.length != 1) return;
      } catch (_) {
        if (mounted) {
          setState(() {
            _manualOrg = true;
            _error = 'Could not list organizations. Enter your organization name to continue.';
          });
        }
        return;
      } finally {
        if (mounted) setState(() => _signingIn = false);
      }
    }
    await _signIn();
    if (mounted && _signedIn && _capabilities != null) await _save();
  }

  String get _host => _custom
      ? (CloneRequest.remoteHost(
              GitAccount.normalizeRepositoryUrl(_repository.text),
            ) ??
            '')
      : _preset?.requiresInstance == false
      ? _preset!.defaultHost
      : _instanceUri?.host ?? '';

  bool get _showUsername => _identityAccess == null || _method == 'System Git';

  late final _id =
      widget.account?.id ?? DateTime.now().microsecondsSinceEpoch.toString();

  GitAccount? get _existingIdentity {
    final account = widget.account;
    return account != null &&
            account.provider == _provider &&
            account.method == _method &&
            account.instanceUrl == _instanceUri?.toString() &&
            account.host.toLowerCase() == _host &&
            account.username == _username.text.trim()
        ? account
        : null;
  }

  List<GitAuthenticationMethod> get _methods {
    final list =
        _preset?.authenticationMethods(
          managedTokenStorage: _managedTokens != null,
        ) ??
        _fallbackMethods;
    final caps = _capabilities;
    if (caps == null) return list;
    return [
      if (list.contains(GitAuthenticationMethod.accessToken))
        GitAuthenticationMethod.accessToken,
      if (caps.offersBrowser(_draft))
        GitAuthenticationMethod.credentialManager
      else
        GitAuthenticationMethod.systemGit,
      if ((_method == 'System Git' || _server) && caps.offersBrowser(_draft))
        GitAuthenticationMethod.systemGit,
      GitAuthenticationMethod.sshKey,
    ];
  }

  GitAccount get _draft => _account(_signedIn ? _verifiedIdentity : null);

  GitAccount _account(AuthenticatedIdentity? identity) => GitAccount(
    id: _id,
    provider: _provider,
    host: _host,
    instanceUrl: _instanceUri?.toString(),
    label: widget.account?.legacyLabel ?? _username.text.trim(),
    username:
        identity?.username ??
        (_showUsername || _existingIdentity != null
            ? _username.text.trim()
            : ''),
    method: _method,
    identity: identity ?? _existingIdentity?.identity,
    credentialMetadata: _method == 'Existing SSH identity'
        ? [
            if (_selectedKey?.keyPath case final path?)
              GitCredential(
                id: _id,
                method: GitAuthenticationMethod.sshKey,
                transport: GitTransport.ssh,
                reference: path,
                sshUsername: _sshCredential(_existingIdentity)?.sshUsername,
                fingerprint: _selectedKey!.fingerprint.isEmpty
                    ? null
                    : _selectedKey!.fingerprint,
              ),
          ]
        // Preserve previously linked keys only for an unchanged saved profile.
        : _existingIdentity?.credentialMetadata ?? const [],
    repositoryUrl:
        _repository.text.trim().isEmpty ||
            (_method == 'OAuth' || _method == 'Access Token')
        ? null
        : _method == 'Existing SSH identity'
        ? _repository.text.trim()
        : GitAccount.normalizeRepositoryUrl(_repository.text),
  );
  String? _error;

  @override
  void dispose() {
    _instance.dispose();
    _capabilities?.discardPending(_id);
    _token.dispose();
    _repository.dispose();
    _username.dispose();
    _keyName.dispose();
    _keyComment.dispose();
    super.dispose();
  }

  String? _required(String? value) =>
      value == null || value.trim().isEmpty ? 'This field is required.' : null;

  String? _validateInstance(String? _) => _instanceUri == null
      ? _organization
            ? 'Enter your Azure DevOps organization name.'
            : 'Enter an HTTPS instance URL without credentials, a query, or a fragment.'
      : null;

  String? _validateRepository(String? _) {
    final account = _draft;
    final url = account.repositoryUrl;
    if (_custom && url == null) {
      return 'Enter a repository URL.';
    }
    if (url == null || account.acceptsRepository(url)) return null;
    return account.usesSsh
        ? 'Enter an SSH clone URL for this provider.'
        : 'Enter an HTTPS clone URL for this provider without a password or token.';
  }

  Future<void> _save() async {
    if (_organization && _instanceUri == null) {
      setState(() => _error = 'Enter or choose an organization.');
      return;
    }
    if (!_form.currentState!.validate()) {
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    var account = _draft;
    var wroteToken = account.usesBrowser && _signedIn;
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
              ? null
              : false,
        );
      } catch (_) {
        final previous = widget.account;
        final replacesExistingToken =
            previous?.managedSecret == true &&
            previous!.storageId == account.storageId &&
            previous.host == account.host &&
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
          when old.managedSecret &&
              (!account.managedSecret ||
                  old.baseUri != account.baseUri ||
                  old.storageId != account.storageId ||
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

  Future<void> _verifyAndSaveSsh() async {
    if (!_form.currentState!.validate()) return;
    if (!_showTestRepository && _preset?.canProbeHost == true) {
      await _signIn(verifyOnly: true);
      if (mounted && _signedIn) {
        await _save();
      } else if (mounted) {
        setState(() => _showTestRepository = true);
      }
      return;
    }
    if (!_showTestRepository || _repository.text.trim().isEmpty) {
      setState(() {
        _showTestRepository = true;
        _error = 'Enter an SSH clone URL to verify the connection.';
      });
      return;
    }
    if (!_signedIn) await _signIn(verifyOnly: true);
    if (mounted && _signedIn) await _save();
  }

  Future<void> _signIn({bool verifyOnly = false}) async {
    final access = widget.hostedAccess;
    if (!_form.currentState!.validate()) return;
    final account = _draft;
    if (access == null ||
        !(verifyOnly
            ? access.supports(account)
            : access.canStartSignIn(account))) {
      setState(
        () => _error =
            'Connection unavailable. Check the provider and server address.',
      );
      return;
    }
    if (_showUsername && account.usesGitHubHttps && account.username.isEmpty) {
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

  Future<void> _keyTask(Future<void> Function() work) async {
    setState(() {
      _keyBusy = true;
      _keyError = null;
    });
    try {
      await work();
    } on HostedAccountFailure catch (error) {
      if (mounted) setState(() => _keyError = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _keyError = 'Could not complete the SSH key action.');
      }
    } finally {
      if (mounted) setState(() => _keyBusy = false);
    }
  }

  void _selectKey(SshIdentity? key) => setState(() {
    _selectedKey = key;
    _signedIn = false;
    _publicKey = null;
    _keyError = null;
  });

  Future<void> _browseKey(SshIdentityAccess access) => _keyTask(() async {
    final path = await widget.chooseKeyFile!();
    if (path == null || path.trim().isEmpty) return;
    final identity = await access.inspectSshKey(path);
    if (_rsaOnly && identity.algorithm != 'RSA') {
      throw const HostedAccountFailure(
        'Choose an RSA private key for Azure DevOps.',
      );
    }
    if (mounted) _selectKey(identity);
  });

  Future<void> _generateKey(SshIdentityAccess access) => _keyTask(() async {
    final name = _keyName.text.trim();
    final comment = _keyComment.text.trim();
    final identity = await access.generateSshKey(
      fileName: name,
      comment: comment,
      rsa: _rsaOnly,
    );
    final publicKey = await access.readSshPublicKey(identity.keyPath!);
    if (!mounted) return;
    setState(() {
      _selectedKey = identity;
      _signedIn = false;
      _publicKey = publicKey;
      _generating = false;
      _sshIdentities = null;
    });
  });

  Future<void> _showPublicKey(SshIdentityAccess access) => _keyTask(() async {
    final publicKey = await access.readSshPublicKey(_selectedKey!.keyPath!);
    if (mounted) setState(() => _publicKey = publicKey);
  });

  Widget _keyChoice(
    SshIdentity identity, {
    required bool selected,
    required bool agent,
    required VoidCallback? onTap,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final layout = WorkspaceLayout.of(context);
    final path = identity.keyPath?.replaceAll(r'\', '/');
    final name =
        path?.split('/').last ??
        (identity.comment.isEmpty ? 'SSH agent identity' : identity.comment);
    final sshDirectory = path?.lastIndexOf('/.ssh/') ?? -1;
    final location = sshDirectory < 0
        ? path
        : '~${path!.substring(sshDirectory)}';
    final detail = [
      if (identity.fingerprint.isNotEmpty) identity.fingerprint,
      ?location,
    ].join(' · ');
    final algorithm = identity.algorithm == 'ED25519'
        ? 'Ed25519'
        : identity.algorithm;
    return Semantics(
      selected: selected,
      child: OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          backgroundColor: selected ? colors.surfaceContainerLow : null,
          side: BorderSide(color: selected ? colors.primary : colors.outline),
          padding: EdgeInsets.all(layout.sm),
        ),
        child: Row(
          spacing: layout.sm,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              selected
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              color: selected ? colors.primary : colors.onSurfaceVariant,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: layout.xs,
                children: [
                  Row(
                    spacing: layout.xs,
                    children: [
                      Expanded(
                        child: Text(
                          name,
                          style: workspaceMono.copyWith(
                            fontWeight: selected
                                ? FontWeight.w700
                                : FontWeight.w400,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: agent
                              ? colors.secondaryContainer
                              : colors.surfaceContainerHigh,
                          borderRadius: BorderRadius.circular(layout.sm),
                        ),
                        child: Padding(
                          padding: EdgeInsets.symmetric(horizontal: layout.sm),
                          child: Text(
                            [
                              if (algorithm.isNotEmpty) algorithm,
                              agent ? 'Agent' : 'Key file',
                            ].join(' · '),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: agent
                                  ? colors.onSecondaryContainer
                                  : colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (detail.isNotEmpty)
                    Tooltip(
                      message: detail,
                      child: Text(
                        detail,
                        style: workspaceMono.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sshIdentityList(SshIdentityAccess access) {
    final layout = WorkspaceLayout.of(context);
    final theme = Theme.of(context);
    final busy = _busy || _keyBusy;
    final selected = _selectedKey;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: layout.xs,
      children: [
        OverflowBar(
          alignment: MainAxisAlignment.spaceBetween,
          overflowAlignment: OverflowBarAlignment.start,
          spacing: layout.sm,
          overflowSpacing: layout.xs,
          children: [
            Text('SSH identity', style: theme.textTheme.labelLarge),
            SegmentedButton<bool>(
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                backgroundColor: theme.colorScheme.surfaceContainerLow,
                selectedBackgroundColor:
                    theme.colorScheme.surfaceContainerLowest,
                selectedForegroundColor: theme.colorScheme.onSurface,
              ),
              segments: const [
                ButtonSegment(value: false, label: Text('Existing / Agent')),
                ButtonSegment(value: true, label: Text('Generate key')),
              ],
              selected: {_generating},
              onSelectionChanged: busy
                  ? null
                  : (selection) {
                      setState(() {
                        _generating = selection.single;
                        if (_generating && _keyName.text.isEmpty) {
                          _keyName.text = _rsaOnly
                              ? 'id_rsa_git_workspace'
                              : 'id_ed25519_git_workspace';
                        }
                      });
                    },
            ),
          ],
        ),
        if (!_generating) ...[
          FutureBuilder<List<SshIdentity>>(
            future: _sshIdentities ??= Future.sync(
              access.discoverSshIdentities,
            ),
            builder: (context, snapshot) {
              final entries = (snapshot.data ?? const <SshIdentity>[]).where(
                (key) => !_rsaOnly || key.algorithm == 'RSA',
              );
              final files = {
                for (final key in entries)
                  if (key.keyPath != null) key.keyPath!: key,
                if (selected?.keyPath case final path?)
                  if (!entries.any((key) => key.keyPath == path))
                    path: selected!,
              };
              final agentKeys = {
                for (final key in entries)
                  if (key.keyPath == null) key.fingerprint: key,
              };
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: layout.xs,
                children: [
                  if (snapshot.connectionState != ConnectionState.done)
                    const Text('Finding SSH identities…')
                  else if (snapshot.hasError)
                    const Text('Could not find SSH identities.')
                  else if (files.isEmpty && agentKeys.isEmpty)
                    const Text('No compatible SSH keys found.'),
                  for (final key in files.values)
                    _keyChoice(
                      key,
                      agent: agentKeys.containsKey(key.fingerprint),
                      selected: key.keyPath == selected?.keyPath,
                      onTap: busy ? null : () => _selectKey(key),
                    ),
                  for (final key in agentKeys.values)
                    if (!files.values.any(
                      (file) => file.fingerprint == key.fingerprint,
                    ))
                      _keyChoice(
                        key,
                        agent: true,
                        selected: false,
                        onTap: null,
                      ),
                ],
              );
            },
          ),
          Wrap(
            spacing: layout.sm,
            children: [
              if (widget.chooseKeyFile != null)
                TextButton.icon(
                  onPressed: busy ? null : () => _browseKey(access),
                  icon: const Icon(Icons.folder_open),
                  label: const Text('Browse private key file…'),
                ),
              TextButton(
                onPressed: busy || selected == null
                    ? null
                    : () => _selectKey(null),
                child: Text(
                  selected == null
                      ? 'Using system SSH / agent'
                      : 'Use system SSH / agent',
                ),
              ),
              if (selected?.keyPath != null && _publicKey == null)
                TextButton(
                  onPressed: busy ? null : () => _showPublicKey(access),
                  child: const Text('Show public key'),
                ),
            ],
          ),
        ],
        if (_generating) ...[
          Text(
            _rsaOnly
                ? 'Azure DevOps accepts RSA keys only, so a 4096-bit RSA key is created.'
                : 'Creates an Ed25519 key in your SSH folder. An existing key is never overwritten.',
            style: theme.textTheme.bodySmall,
          ),
          TextField(
            controller: _keyName,
            enabled: !busy,
            decoration: const InputDecoration(labelText: 'Key file name'),
          ),
          TextField(
            controller: _keyComment,
            enabled: !busy,
            decoration: const InputDecoration(labelText: 'Comment'),
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilledButton(
              onPressed: busy ? null : () => _generateKey(access),
              child: Text(_keyBusy ? 'Generating…' : 'Create key'),
            ),
          ),
        ],
        if (_keyBusy && !_generating) const LinearProgressIndicator(),
        if (_keyError case final error?)
          Semantics(
            liveRegion: true,
            child: Text(
              error,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        if (_publicKey case final publicKey?) ...[
          Text(
            'Add this public key to your provider’s SSH key settings. '
            'The key has no passphrase; to add one, run ssh-keygen -p -f on the key file.',
            style: theme.textTheme.bodySmall,
          ),
          SelectableText(publicKey, style: workspaceMono),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                await Clipboard.setData(ClipboardData(text: publicKey));
                messenger.showSnackBar(
                  const SnackBar(content: Text('Public key copied.')),
                );
              },
              icon: const Icon(Icons.copy, size: 16),
              label: const Text('Copy public key'),
            ),
          ),
        ],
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
        for (final preset in GitProvider.values)
          preset.label: preset.requiresInstance
              ? preset.label
              : '${preset.label} (${preset.defaultHost})',
        if (GitProvider.find(_provider) == null) _provider: _provider,
      },
      onChanged: _busy
          ? null
          : (value) {
              if (value == null || value == _provider) return;
              setState(() {
                _provider = value;
                _signedIn = false;
                _resetKey();
                _capabilities?.discardPending(_id);
                _organizations = [];
                _manualOrg = false;
                _instance.clear();
                _username.clear();
                _repository.clear();
                _showTestRepository = _custom;
                _error = null;
                final methods = _methods;
                _method =
                    methods.contains(GitAuthenticationMethod.credentialManager)
                    ? 'OAuth'
                    : methods.first.legacyValue;
                _reveal = false;
                _token.clear();
              });
            },
    );
    final instance = TextFormField(
      controller: _instance,
      enabled: !_busy,
      decoration: InputDecoration(
        hintText: _organization ? 'my-company' : 'git.example.com',
      ),
      validator: _validateInstance,
      onChanged: (_) => setState(() {
        _signedIn = false;
        if (_method == 'OAuth' &&
            _capabilities?.offersBrowser(_draft) == false) {
          _method = 'Access Token';
        }
      }),
    );
    final draft = _draft;
    final methods = _methods;
    final canProbeRepository =
        widget.hostedAccess is RepositoryAccountConnection;
    final verifySsh =
        draft.usesSsh && canProbeRepository && widget.account == null;
    final tabs = methods.reversed.toList();
    final browser = tabs.any(
      (method) =>
          method == GitAuthenticationMethod.credentialManager &&
          method.legacyValue == _method,
    );
    final setupHint =
        _capabilities == null ||
            methods.contains(GitAuthenticationMethod.credentialManager) ||
            draft.usesSsh
        ? null
        : switch (_preset) {
            GitProvider.bitbucketDataCenter => 'Browser sign-in requires Git Credential Manager configured for this server.',
            GitProvider.gitlabSelfManaged => 'Browser sign-in requires an OAuth app or Git Credential Manager configured for this server.',
            GitProvider.gitea || GitProvider.forgejo || GitProvider.codeberg => 'Browser sign-in requires an OAuth app registered for this server.',
            _ => null,
          };
    final browserConnect =
        browser &&
        _capabilities != null &&
        (_existingIdentity == null || widget.account == null);
    final canSignIn =
        widget.hostedAccess?.canStartSignIn(draft) == true &&
        !draft.usesAccessToken;
    final username = TextFormField(
      controller: _username,
      enabled: !_busy,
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
                        : 'Account labels are generated automatically from your verified identity.',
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
                if (_server) labeled('Instance URL', instance),
                if (_organization && !_findOrg)
                  labeled(
                    'Organization',
                    _organizations.isEmpty
                        ? instance
                        : WorkspaceDropdown<String>(
                            value: _instance.text,
                            options: {
                              '': 'Choose organization',
                              for (final org in _organizations) org: org,
                            },
                            onChanged: _busy
                                ? null
                                : (v) => setState(() {
                                    _instance.text = v ?? '';
                                    _signedIn = false;
                                  }),
                          ),
                  ),
                Text(
                  'Authentication method',
                  style: theme.textTheme.labelMedium,
                ),
                DefaultTabController(
                  key: ValueKey((_provider, _method, tabs.length)),
                  length: tabs.length,
                  initialIndex: tabs
                      .indexWhere((method) => method.legacyValue == _method)
                      .clamp(0, tabs.length - 1),
                  child: IgnorePointer(
                    ignoring: _busy,
                    child: TabBar(
                      isScrollable: true,
                      tabAlignment: TabAlignment.start,
                      indicator: UnderlineTabIndicator(
                        borderSide: BorderSide(
                          color: theme.colorScheme.primary,
                          width: 2,
                        ),
                      ),
                      indicatorSize: TabBarIndicatorSize.tab,
                      labelColor: theme.colorScheme.primary,
                      unselectedLabelColor: theme.colorScheme.onSurfaceVariant,
                      tabs: [
                        for (final method in tabs)
                          Tab(
                            height: layout.controlHeight,
                            text:
                                method ==
                                    GitAuthenticationMethod.credentialManager
                                ? 'OAuth'
                                : method.label,
                          ),
                      ],
                      onTap: (index) {
                        final method = tabs[index].legacyValue;
                        if (_busy || method == _method) return;
                        setState(() {
                          _method = method;
                          _capabilities?.discardPending(_id);
                          _organizations = [];
                          _manualOrg = false;
                          _reveal = false;
                          _token.clear();
                          _repository.clear();
                          _showTestRepository = _custom;
                          _resetKey();
                          _signedIn = false;
                          _error = null;
                        });
                      },
                    ),
                  ),
                ),
                if (widget.hostedAccess case final SshIdentityAccess access
                    when draft.usesSsh)
                  _sshIdentityList(access),
                if (draft.usesSsh && widget.hostedAccess is! SshIdentityAccess)
                  const Text(
                    'Uses keys from your SSH configuration and agent.',
                  ),
                if (_showUsername && draft.usesGitHubHttps)
                  labeled('Username', username),
                if (draft.requiresRepository &&
                    canProbeRepository &&
                    !_custom &&
                    !_showTestRepository &&
                    !browser &&
                    !verifySsh)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton(
                      onPressed: _busy
                          ? null
                          : () => setState(() => _showTestRepository = true),
                      child: const Text('Add a test repository'),
                    ),
                  ),
                if (draft.requiresRepository &&
                    canProbeRepository &&
                    (_showTestRepository || browser || _custom)) ...[
                  if (!draft.usesSsh && !browser)
                    labeled('Username (optional)', username),
                  labeled(
                    verifySsh
                        ? 'SSH clone URL'
                        : browser
                        ? 'Repository URL'
                        : _custom
                        ? 'Repository URL'
                        : 'Repository URL for testing (optional)',
                    TextFormField(
                      controller: _repository,
                      enabled: !_busy,
                      decoration: InputDecoration(
                        hintText: draft.usesSsh
                            ? 'git@host:owner/repository.git'
                            : 'https://host/owner/repository.git',
                      ),
                      onChanged: (_) => setState(() {
                        _signedIn = false;
                      }),
                      validator: _validateRepository,
                    ),
                  ),
                ],
                if (_draft.usesAccessToken)
                  labeled(
                    'Personal access token',
                    TextFormField(
                      controller: _token,
                      obscureText: !_reveal,
                      enableSuggestions: false,
                      autocorrect: false,
                      enabled: !_busy,
                      decoration: InputDecoration(
                        suffixIcon: IconButton(
                          tooltip: _reveal ? 'Hide token' : 'Show token',
                          icon: Icon(
                            _reveal
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                          ),
                          onPressed: () => setState(() => _reveal = !_reveal),
                        ),
                      ),
                      validator: (value) {
                        if (_managedTokens == null || !_draft.usesProviderApi) {
                          return 'Access token storage is unavailable.';
                        }
                        final existing = widget.account;
                        if (existing?.usesAccessToken == true &&
                            (!_showUsername ||
                                existing!.username.toLowerCase() ==
                                    _draft.username.toLowerCase()) &&
                            existing!.baseUri == _draft.baseUri &&
                            existing.provider == _provider) {
                          return null;
                        }
                        return _required(value);
                      },
                    ),
                  ),
                if (draft.usesAccessToken && _capabilities != null)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _preset!.tokenHint,
                        style: theme.textTheme.bodySmall,
                      ),
                      TextButton.icon(
                        icon: const Icon(Icons.open_in_new),
                        onPressed: _busy || draft.baseUri == null
                            ? null
                            : () async {
                                try {
                                  await _capabilities!.openTokenSettings(draft);
                                } catch (_) {
                                  if (mounted) {
                                    setState(
                                      () => _error = 'Could not open token settings in your browser.',
                                    );
                                  }
                                }
                              },
                        label: const Text('Open token settings'),
                      ),
                    ],
                  ),
                if (setupHint != null)
                  Text(setupHint, style: theme.textTheme.bodySmall),
                if (browser)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(
                        layout.controls.radius,
                      ),
                    ),
                    child: Padding(
                      padding: EdgeInsets.all(layout.sm),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (_capabilities != null)
                            FutureBuilder<bool>(
                              future: _managerAvailable,
                              builder: (context, status) {
                                if (status.connectionState !=
                                    ConnectionState.done) {
                                  return const Text(
                                    'Checking Git Credential Manager…',
                                  );
                                }
                                if (status.data != true) {
                                  return const Text(
                                    'Install Git Credential Manager in Desktop setup, then reopen this dialog.',
                                  );
                                }
                                return TextButton.icon(
                                  icon: const Icon(Icons.open_in_new),
                                  onPressed: _busy || _keyBusy
                                      ? null
                                      : _connect,
                                  label: WorkspaceBusyLabel(
                                    _preset == GitProvider.azure
                                        ? 'Sign in with Microsoft'
                                        : 'Sign in with ${draft.provider}',
                                    _signingIn ? 'Connecting…' : 'Saving…',
                                    busy: _busy,
                                  ),
                                );
                              },
                            )
                          else
                            Text(
                              _signedIn
                                  ? switch (_verifiedIdentity) {
                                      final identity? =>
                                        'Connected as ${identity.username ?? identity.displayName ?? identity.id}',
                                      null => 'Connection verified',
                                    }
                                  : 'Continue in your browser to authorize ${draft.provider}.',
                              style: theme.textTheme.bodySmall,
                            ),
                          if (_capabilities == null)
                            TextButton(
                              onPressed: _busy || !canSignIn ? null : _connect,
                              child: Text(
                                _signedIn
                                    ? 'Reconnect'
                                    : _signingIn
                                    ? 'Connecting…'
                                    : 'Connect with ${draft.provider}',
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                if (verifySsh && _showTestRepository)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton(
                      onPressed: _busy || _keyBusy ? null : _save,
                      child: const Text('Save without verification'),
                    ),
                  ),
                if (draft.hasRepositoryConnection &&
                    canProbeRepository &&
                    !canSignIn &&
                    !verifySsh)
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
                if (_verifiedIdentity case final identity?
                    when _signedIn && !browser)
                  Text(
                    'Verified as ${identity.username ?? identity.displayName ?? identity.id}',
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
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: layout.sm,
            children: [
              const Divider(height: 1),
              OverflowBar(
                alignment: MainAxisAlignment.end,
                overflowAlignment: OverflowBarAlignment.end,
                spacing: layout.sm,
                overflowSpacing: layout.sm,
                children: [
                  OutlinedButton(
                    onPressed: _busy ? null : () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  if (!browserConnect)
                    FilledButton(
                      onPressed:
                          _busy ||
                              _keyBusy ||
                              (browser &&
                                  _capabilities == null &&
                                  widget.account == null &&
                                  widget.hostedAccess != null &&
                                  !_signedIn)
                          ? null
                          : verifySsh
                          ? _verifyAndSaveSsh
                          : _save,
                      child: WorkspaceBusyLabel(
                        widget.account != null
                            ? 'Save changes'
                            : verifySsh
                            ? 'Verify and Connect'
                            : draft.usesAccessToken
                            ? 'Verify and connect'
                            : 'Add credential',
                        _signingIn ? 'Connecting…' : 'Saving…',
                        busy: _busy,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}
