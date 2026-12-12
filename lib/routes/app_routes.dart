import '../domains/repositories/models/discovery_scan.dart';
import '../domains/settings/git_diagnostics.dart';
import '../domains/settings/app_settings.dart';
import '../domains/settings/settings_service.dart';

import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:route_definer/material.dart';

import '../app/workspace_dependencies.dart';
import '../domains/accounts/contracts/hosted_account_access.dart';
import '../domains/accounts/models/git_account.dart';
import '../domains/repositories/contracts/clone_repository.dart';
import '../domains/repositories/contracts/repository_launcher.dart';
import '../domains/repositories/contracts/synchronize_operations.dart';
import '../domains/repositories/models/catalog_repository.dart';
import '../domains/repositories/models/checkout.dart';
import '../domains/repositories/models/git_failure.dart';
import '../features/settings/settings_page.dart';
import '../features/setup/setup_page.dart';
import '../presentation/containers/main/workspace_shell.dart';
import '../presentation/views/accounts/forms/account_editor.dart';
import '../presentation/views/accounts/modals/account_connection_dialog.dart';
import '../presentation/views/accounts/pages/accounts_page.dart';
import '../presentation/views/repositories/modals/auto_discover_dialog.dart';
import '../presentation/views/repositories/pages/branches_page.dart';
import '../presentation/views/repositories/modals/clone_dialog.dart';
import '../presentation/views/repositories/modals/link_repository_dialog.dart';
import '../presentation/views/repositories/modals/repository_action_error_dialog.dart';
import '../presentation/views/repositories/pages/repositories_page.dart';
import '../presentation/views/repositories/widgets/repository_action_menu.dart';
import 'workspace_tab.dart';

class WorkspaceNavigation {
  WorkspaceNavigation(this.dependencies);

  final WorkspaceDependencies dependencies;
  late final _settings = SettingsService(dependencies.store);
  late final WorkspaceTab _startupTab = switch (_settings.read(
        AppSettings.startupPage,
      ) ??
      dependencies.defaultStartupPage) {
    StartupPage.accounts => WorkspaceTab.accounts,
    StartupPage.repositories => WorkspaceTab.repositories,
    StartupPage.lastOpened => WorkspaceTab.values.byName(
      (_settings.read(AppSettings.lastOpenedPage) ??
              RememberedPage.repositories)
          .name,
    ),
  };

  Future<void> _rememberTab(WorkspaceTab tab) async {
    final destination = RememberedPage.values.byName(tab.name);
    try {
      await _settings.edit((draft) {
        if (draft.read(AppSettings.startupPage) == StartupPage.lastOpened) {
          draft.write(AppSettings.lastOpenedPage, destination);
        }
      });
    } catch (_) {
      // Navigation remains available if writing optional restoration state fails.
    }
  }

  late final RouteDefinerRouter router = createMaterialRouter(
    routes: [
      RouteDefiner<void>.simple(
        path: '/',
        builder: (_) => _buildWorkspace(_startupTab),
      ),
      RouteDefiner<void>.simple(
        path: '/settings/advanced',
        builder: (context) => Scaffold(
          appBar: AppBar(
            leading: BackButton(
              onPressed: () => router.go(WorkspaceTab.settings.path),
            ),
            title: const Text('Advanced Settings'),
          ),
          body: _buildSettings(context, compactMac: false),
        ),
      ),
      for (final tab in WorkspaceTab.values)
        RouteDefiner<void>.simple(
          path: tab.path,
          builder: (_) => _buildWorkspace(tab),
        ),
      RouteDefiner<void>.simple(
        path: '/accounts/new',
        builder: (_) => Scaffold(body: _buildAccountEditor()),
      ),
      RouteDefiner<void>(
        path: '/accounts/:id/edit',
        builder: (_, route) => _editAccount(route.uriParams?['id'] ?? ''),
      ),
      if (dependencies.clone case final clone?)
        RouteDefiner<void>.simple(
          path: '/repositories/clone',
          builder: (_) => Scaffold(body: Center(child: _buildClone(clone))),
        ),
    ],
  );

  Widget _buildWorkspace(WorkspaceTab initialTab) => WorkspaceShell(
    initialTab: initialTab,
    onTabSelected: (tab) {
      if (_settings.read(AppSettings.startupPage) == StartupPage.lastOpened) {
        unawaited(_rememberTab(tab));
      }
    },
    pages: {
      WorkspaceTab.accounts: (context) => AccountsPage(
        accounts: dependencies.accounts,
        repositories: dependencies.repositories,
        onAdd: () => _openAccount(context),
        onEdit: (account) => _openAccount(context, account),
        onRemove: (account) => _removeAccount(context, account),
        hostedAccess: dependencies.hostedAccountAccess,
        onSelect: (account) => _selectDefaultAccount(context, account),
        onTestConnection: dependencies.hostedAccountAccess == null
            ? null
            : (account) => _openAccountConnection(context, account),
        onReauthenticate: dependencies.hostedAccountAccess == null
            ? null
            : (account) => _openAccountConnection(
                context,
                account,
                reauthenticate: true,
              ),
      ),
      WorkspaceTab.repositories: _buildRepositories,
      WorkspaceTab.settings: (context) => _buildSettings(
        context,
        compactMac:
            !kIsWeb && Theme.of(context).platform == TargetPlatform.macOS,
      ),
    },
  );

  Widget _buildSettings(
    BuildContext context, {
    required bool compactMac,
  }) => SettingsPage(
    store: dependencies.store,
    compactMac: compactMac,
    notifications: dependencies.notifications,
    onDiscoverRepositories: _canDiscover ? () => _openDiscovery(context) : null,
    repositories: dependencies.repositories,
    defaultStartupPage: dependencies.defaultStartupPage,
    chooseDirectory: dependencies.chooseDirectory,
    onFoldersChanged: dependencies.repositories.refreshLocal,
    dirtyPullConfirmationAvailable:
        dependencies.synchronize is ConfirmedPullOperations,
    catalogSchedulingAvailable: dependencies.hostedCatalogSchedulingAvailable,
    onRefreshCatalog: dependencies.hostedAccountAccess == null
        ? null
        : dependencies.repositories.refreshHosted,
    launchRepository: dependencies.launchRepository,
    installedRepositoryApps: dependencies.installedRepositoryApps,
    preferencesFiles: dependencies.preferencesFiles,
    loginStartup: dependencies.loginStartup,
    onMonitoredRootAdded: dependencies.repositories.refreshAddedRoot,
    backgroundFetchAvailable:
        dependencies.backgroundFetchAvailable &&
        dependencies.synchronize != null,
    releaseChecks: dependencies.releaseChecks,
    checkGitExecutable: dependencies.checkGitExecutable,
    openSupportLink: dependencies.openSupportLink,
    systemCredentialPreferenceAvailable:
        dependencies.systemCredentialPreferenceAvailable,
    gitDiagnostics: switch (dependencies.setupTools) {
      final GitDiagnostics diagnostics => diagnostics,
      _ => null,
    },
    openDesktopSetup: switch (dependencies.setupTools) {
      final tools? => () async {
        final settings = SettingsService(dependencies.store);
        final previousGit = settings.read(AppSettings.gitExecutable);
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => SetupPage(
              tools: tools,
              store: dependencies.store,
              checkGitExecutable: dependencies.checkGitExecutable,
            ),
          ),
        );
        if (context.mounted &&
            previousGit != settings.read(AppSettings.gitExecutable)) {
          await dependencies.repositories.refreshLocal();
        }
      },
      null => null,
    },
  );

  Future<void> _selectDefaultAccount(
    BuildContext context,
    GitAccount account,
  ) async {
    try {
      final current = dependencies.accounts.find(account.id);
      if (current == null) return;
      await dependencies.accounts.save(current, asDefault: true);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not select the default credential.'),
          ),
        );
      }
    }
  }

  void _openAccountConnection(
    BuildContext context,
    GitAccount account, {
    bool reauthenticate = false,
  }) {
    final access = dependencies.hostedAccountAccess;
    if (access == null) return;
    showDialog<void>(
      context: context,
      builder: (_) => AccountConnectionDialog(
        account: account,
        access: access,
        reauthenticate: reauthenticate,
        onVerified: () => unawaited(dependencies.repositories.refreshHosted()),
      ),
    );
  }

  void _openAccount(BuildContext context, [GitAccount? account]) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _buildAccountEditor(account),
    );
  }

  Future<void> _removeAccount(BuildContext context, GitAccount account) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Remove ${account.label}?'),
        content: const Text(
          'This removes the profile and its app-managed credentials. SSH keys and local repositories stay on this device.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Remove account'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      if (dependencies.hostedAccountAccess case final ManagedTokenAccess access
          when account.managedSecret) {
        await access.removeToken(account);
      }
      await dependencies.accounts.remove(account.id);
      if (context.mounted && dependencies.hostedAccountAccess != null) {
        unawaited(dependencies.repositories.refreshHosted());
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not remove the profile. Try again.'),
          ),
        );
      }
    }
  }

  Widget _buildAccountEditor([GitAccount? account]) => AccountEditor(
    accounts: dependencies.accounts,
    account: account,
    hostedAccess: dependencies.hostedAccountAccess,
    chooseKeyFile: dependencies.chooseKeyFile,
    onSaved: () {
      if (dependencies.hostedAccountAccess != null) {
        unawaited(dependencies.repositories.refreshHosted());
      }
    },
  );

  Widget _editAccount(String id) {
    final account = dependencies.accounts.find(id);
    if (account != null) {
      return Scaffold(body: _buildAccountEditor(account));
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Account unavailable')),
      body: Center(
        child: TextButton(
          onPressed: () => router.go(WorkspaceTab.accounts.path),
          child: const Text('Back to accounts'),
        ),
      ),
    );
  }

  Widget _buildRepositories(BuildContext context) => RepositoriesPage(
    repositories: dependencies.repositories,
    accounts: dependencies.hostedAccountAccess == null
        ? null
        : dependencies.accounts,
    onLink: _canLink ? () => _openLink(context) : null,
    onLinkCatalog: _canLink ? (repo) => _openLink(context, repo) : null,
    onAutoDiscover: _canDiscover ? () => _openDiscovery(context) : null,
    onClone: switch (dependencies.clone) {
      final clone? => () => _openClone(context, clone),
      null => null,
    },
    onCloneUrl: switch (dependencies.clone) {
      final clone? => (url) => _openClone(context, clone, url),
      null => null,
    },
    actions: {
      if (dependencies.launchRepository != null)
        for (final (action, target) in [
          (RepositoryAction.openFolder, RepositoryTarget.folder),
          (RepositoryAction.openTerminal, RepositoryTarget.terminal),
          (RepositoryAction.openEditor, RepositoryTarget.editor),
        ])
          action: (repo) => _launch(context, repo, action, target),
      if (dependencies.branches != null)
        RepositoryAction.branches: (repo) => _openBranches(context, repo),
      if (dependencies.synchronize != null)
        for (final action in [
          RepositoryAction.synchronize,
          RepositoryAction.fetch,
          RepositoryAction.pull,
        ])
          action: (repo) => _runGitOperation(context, repo, action),
    },
  );

  bool get _canDiscover =>
      dependencies.scanCheckoutFolders != null &&
      dependencies.validateCheckout != null;

  Future<void> _openDiscovery(BuildContext context) async {
    final scan = dependencies.scanCheckoutFolders!;
    final validate = dependencies.validateCheckout!;
    final settings = SettingsService(dependencies.store);
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AutoDiscoverDialog(
        scan: scan,
        validate: validate,
        register: dependencies.repositories.registerAll,
        chooseDirectory: dependencies.chooseDirectory,
        monitoredFolders: settings.read(AppSettings.monitoredFolders),
        initialDeep: settings.read(AppSettings.deepDiscovery),
        excludes: [
          if (settings.read(AppSettings.skipCommonFolders))
            ...commonDiscoveryExclusions,
          ...settings.read(AppSettings.excludedFolders),
        ],
        knownFolders: dependencies.repositories.registeredPaths,
        matchesHosted: dependencies.repositories.matchesHosted,
      ),
    );
  }

  bool get _canLink =>
      dependencies.chooseDirectory != null &&
      dependencies.validateCheckout != null;

  void _openLink(BuildContext context, [CatalogRepository? expected]) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => LinkRepositoryDialog(
        chooseDirectory: dependencies.chooseDirectory!,
        validate: dependencies.validateCheckout!,
        register: dependencies.repositories.register,
        expectedRepository: expected,
      ),
    );
  }

  Future<void> _launch(
    BuildContext context,
    Checkout checkout,
    RepositoryAction action,
    RepositoryTarget target,
  ) async {
    do {
      try {
        await dependencies.launchRepository!(checkout.path, target);
        return;
      } on GitFailure catch (error) {
        if (!context.mounted ||
            !await _showActionError(context, checkout, action, [error])) {
          return;
        }
      }
    } while (context.mounted);
  }

  VoidCallback? _openRepositoryTerminal(
    BuildContext context,
    Checkout checkout,
  ) => dependencies.launchRepository == null
      ? null
      : () => _launch(
          context,
          checkout,
          RepositoryAction.openTerminal,
          RepositoryTarget.terminal,
        );

  Future<bool> _showActionError(
    BuildContext context,
    Checkout checkout,
    RepositoryAction action,
    List<GitFailure> failures, {
    String? detail,
  }) async =>
      await showDialog<bool>(
        context: context,
        builder: (_) => RepositoryActionErrorDialog(
          title: '${action.label} failed',
          repositoryContext: [checkout.name, ?detail].join(' · '),
          failures: failures,
          onOpenTerminal: action == RepositoryAction.openTerminal
              ? null
              : _openRepositoryTerminal(context, checkout),
        ),
      ) ==
      true;

  Future<void> _openClone(
    BuildContext context,
    CloneRepository clone, [
    String? url,
  ]) async {
    final choose = dependencies.chooseDirectory;
    final chooseCloneDirectory = dependencies.chooseCloneDirectory;
    final folder = chooseCloneDirectory == null
        ? await choose?.call()
        : await chooseCloneDirectory(
            _settings.read(AppSettings.cloneDestination),
          );
    if (!context.mounted ||
        ((chooseCloneDirectory != null || choose != null) && folder == null)) {
      return;
    }
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _buildClone(clone, url, folder),
    );
  }

  Widget _buildClone(CloneRepository clone, [String? url, String? folder]) =>
      CloneDialog(
        initialUrl: url,
        preferredTransport: SettingsService(dependencies.store)
            .read(AppSettings.cloneTransport),
        repositories: dependencies.repositories,
        accounts: dependencies.hostedAccountAccess == null
            ? null
            : dependencies.accounts,
        clone: (request) async {
          final result = await clone(request);
          await dependencies.repositories.register(
            result,
            accountId: request.accountId,
          );
          return result;
        },
        chooseDirectory: dependencies.chooseDirectory,
        initialDestination:
            folder ??
            SettingsService(dependencies.store)
                .read(AppSettings.cloneDestination),
      );

  Future<bool> _confirmPull(BuildContext context, Checkout checkout) async {
    if (!context.mounted) return false;
    final count = checkout.changedFiles;
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(
              count == 0 ? 'Fast-forward pull?' : 'Pull with local changes?',
            ),
            content: Text(
              count == 0
                  ? 'Git will attempt a fast-forward pull in ${checkout.name}.'
                  : '${checkout.name} has $count local ${count == 1 ? 'change' : 'changes'}. Git will attempt a fast-forward pull.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Pull changes'),
              ),
            ],
          ),
        ) ==
        true;
  }

  Future<void> _runGitOperation(
    BuildContext context,
    Checkout checkout,
    RepositoryAction action,
  ) async {
    final operations = dependencies.synchronize!;
    final fetching = action == RepositoryAction.fetch;
    try {
      do {
        final failures = <GitFailure>[];
        String? detail;
        try {
          if (fetching) {
            final outcomes = await operations.fetch(checkout);
            if (outcomes.isEmpty) {
              failures.add(const GitFailure('This repository has no remotes.'));
            }
            for (final outcome in outcomes) {
              if (outcome.error case final message?) {
                final failure = outcome.failure;
                failures.add(
                  GitFailure(
                    '${outcome.remote}: $message',
                    command: failure?.command,
                    output: failure?.output,
                    exitCode: failure?.exitCode,
                  ),
                );
                detail = failures.length == 1 ? outcome.remote : null;
              }
            }
          } else if (operations case final ConfirmedPullOperations guarded
              when _settings.read(AppSettings.confirmDirtyPull) ||
                  !_settings.read(AppSettings.fastForwardPullWhenClean)) {
            await guarded.pullWithConfirmation(checkout, (current) async {
              final confirmationRequired = current.changedFiles == 0
                  ? !_settings.read(AppSettings.fastForwardPullWhenClean)
                  : _settings.read(AppSettings.confirmDirtyPull);
              return !confirmationRequired ||
                  await _confirmPull(context, current);
            });
          } else {
            await operations.pull(checkout);
          }
        } on GitFailure catch (error) {
          failures.add(error);
        } catch (_) {
          failures.add(
            const GitFailure('Could not complete the Git operation.'),
          );
        }
        if (failures.isEmpty || !context.mounted) return;
        final retry = await _showActionError(
          context,
          checkout,
          action,
          failures,
          detail: fetching ? detail : checkout.upstream ?? checkout.branch,
        );
        if (!retry) return;
      } while (context.mounted);
    } finally {
      await dependencies.repositories.refreshAfterGitOperation(
        paths: [checkout.path],
      );
    }
  }

  void _openBranches(BuildContext context, Checkout checkout) {
    final operations = dependencies.branches;
    if (operations == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BranchesPage(
          checkout: checkout,
          operations: operations,
          onChanged: () => dependencies.repositories.refreshAfterGitOperation(
            paths: [checkout.path],
          ),
          onOpenTerminal: _openRepositoryTerminal(context, checkout),
        ),
      ),
    );
  }
}
