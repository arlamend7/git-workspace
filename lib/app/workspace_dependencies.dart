import '../domains/settings/workspace_notifications.dart';
import '../domains/settings/login_startup.dart';
import '../domains/settings/preferences_files.dart';

import 'dart:async';

import '../domains/accounts/contracts/hosted_account_access.dart';
import '../data/accounts/workspace_account_repository.dart';
import '../data/storage/memory_workspace_storage.dart';
import '../domains/accounts/contracts/account_repository.dart';
import '../domains/repositories/contracts/branch_operations.dart';
import '../domains/repositories/contracts/clone_repository.dart';
import '../domains/repositories/contracts/repository_discovery.dart';
import '../domains/repositories/contracts/repository_launcher.dart';
import '../domains/repositories/contracts/synchronize_operations.dart';
import '../domains/repositories/services/background_fetch.dart';
import '../domains/repositories/services/hosted_catalog_refresh.dart';
import '../domains/repositories/services/repositories.dart';
import '../domains/storage/contracts/workspace_storage.dart';
import '../domains/storage/services/workspace_store.dart';
import '../domains/settings/app_settings.dart';
import '../domains/settings/settings_service.dart';
import '../domains/settings/release_checks.dart';
import '../features/settings/about_section.dart';
import '../features/settings/folders_section.dart';
import '../features/settings/git_executable_setting.dart';
import '../features/setup/setup_tools.dart';

/// Owns the application services and the adapters supplied to each entry point.
final class WorkspaceDependencies {
  WorkspaceDependencies({
    WorkspaceStorage? storage,
    WorkspaceStore? workspaceStore,
    required RepositoryDiscovery discovery,
    this.hostedAccountAccess,
    this.clone,
    this.chooseDirectory,
    this.chooseKeyFile,
    LatestWorkspaceRelease? latestRelease,
    this.checkGitExecutable,
    this.setupTools,
    this.openSupportLink,
    this.validateCheckout,
    this.scanCheckoutFolders,
    this.launchRepository,
    this.installedRepositoryApps,
    this.preferencesFiles,
    this.loginStartup,
    this.notifications,
    this.chooseCloneDirectory,
    this.synchronize,
    this.branches,
    this.backgroundFetchAvailable = true,
    this.systemCredentialPreferenceAvailable = false,
  }) : store =
           workspaceStore ??
           WorkspaceStore(storage ?? MemoryWorkspaceStorage()) {
    releaseChecks = latestRelease == null ? null : ReleaseChecks(latestRelease);
    accounts = WorkspaceAccountRepository(store);
    repositories = Repositories(
      store,
      discovery,
      accounts: accounts,
      hostedAccess: hostedAccountAccess,
      validateCheckout: validateCheckout,
    );
  }

  final WorkspaceStore store;
  BackgroundFetch? _backgroundFetch;
  HostedCatalogRefresh? _catalogRefresh;
  bool _started = false;
  late final AccountRepository accounts;
  late final Repositories repositories;
  final HostedAccountAccess? hostedAccountAccess;
  final CloneRepository? clone;
  final ChooseDirectory? chooseDirectory;
  final ChooseFile? chooseKeyFile;
  late final ReleaseChecks? releaseChecks;
  final CheckGitExecutable? checkGitExecutable;
  final SetupTools? setupTools;
  final OpenSupportLink? openSupportLink;
  final ValidateCheckout? validateCheckout;
  final ScanCheckoutFolders? scanCheckoutFolders;
  final RepositoryLauncher? launchRepository;
  final InstalledRepositoryApps? installedRepositoryApps;
  final PreferencesFiles? preferencesFiles;
  final LoginStartup? loginStartup;
  final WorkspaceNotifications? notifications;
  final Future<String?> Function(String?)? chooseCloneDirectory;
  final SynchronizeOperations? synchronize;
  final BranchOperations? branches;
  final bool backgroundFetchAvailable;
  final bool systemCredentialPreferenceAvailable;

  StartupPage get defaultStartupPage =>
      setupTools == null ? StartupPage.accounts : StartupPage.repositories;

  bool get needsSetup {
    if (setupTools == null) return false;
    final settings = SettingsService(store);
    if (settings.read(AppSettings.desktopSetupCompleted) ||
        settings.read(AppSettings.onboardingVersion) != null) {
      return false;
    }
    // Workspaces created before the setup flag was added can already be in use.
    return !_hasEstablishedData('accounts') &&
        !_hasEstablishedData('registeredCheckouts');
  }

  bool _hasEstablishedData(String key) {
    final value = store.get<Object?>(key);
    return value is List && value.isNotEmpty;
  }

  Future<void> initialize() => store.load();

  Future<void> completeSetup(void Function(SettingsDraft) preferences) async {
    await SettingsService(store).edit((draft) {
      preferences(draft);
      draft.write(
        AppSettings.onboardingVersion,
        AppSettings.currentOnboardingVersion,
      );
      draft.write(AppSettings.desktopSetupCompleted, true);
    });
  }

  void startWorkspace() {
    if (_started || needsSetup) return;
    _started = true;
    if (SettingsService(store).read(AppSettings.autoCheckUpdates)) {
      unawaited(releaseChecks?.check());
    }
    final local = repositories.refreshLocal(
      scanMonitoredFolders: SettingsService(store)
          .read(AppSettings.scanOnStartup),
    );
    unawaited(local);
    if (hostedCatalogSchedulingAvailable) {
      _catalogRefresh = HostedCatalogRefresh(store, repositories)..start();
    } else if (SettingsService(store).read(AppSettings.autoRefreshCatalog)) {
      unawaited(repositories.refreshHosted());
    }
    if (synchronize case final operations? when backgroundFetchAvailable) {
      _backgroundFetch = BackgroundFetch(
        store,
        repositories,
        operations,
        onFailure: notifications?.notifyFetchFailure,
      )..start(localReady: local);
    }
  }

  bool get hostedCatalogSchedulingAvailable =>
      backgroundFetchAvailable &&
      hostedAccountAccess is HostedCatalogEligibility;

  void dispose() {
    _catalogRefresh?.dispose();
    _backgroundFetch?.dispose();
    releaseChecks?.dispose();
    repositories.dispose();
    store.dispose();
  }
}
