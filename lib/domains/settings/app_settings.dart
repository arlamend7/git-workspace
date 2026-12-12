enum AppAppearance { system, light, dark }

enum CloneTransport { automatic, https, ssh }

enum InterfaceDensity { comfortable, compact }

enum StartupPage { repositories, accounts, lastOpened }

enum RememberedPage { repositories, accounts, settings }

enum FetchInterval {
  fiveMinutes(5),
  fifteenMinutes(15),
  thirtyMinutes(30),
  oneHour(60),
  twoHours(120);

  const FetchInterval(this.minutes);

  final int minutes;
  Duration get duration => Duration(minutes: minutes);
}

final class Setting<T> {
  const Setting(this.key, this.decode, this.encode);

  final String key;
  final T Function(Object?) decode;
  final Object? Function(T) encode;
}

abstract final class AppSettings {
  static const currentOnboardingVersion = 1;
  static const onboardingVersion = Setting<int?>(
    'onboardingVersion',
    _positiveVersion,
    _positiveVersion,
  );
  static int? _positiveVersion(Object? value) =>
      value is int && value > 0 ? value : null;

  static const appearance = Setting<AppAppearance>(
    'theme',
    _appearance,
    _appearanceName,
  );
  static const interfaceDensity = Setting<InterfaceDensity>(
    'interfaceDensity',
    _interfaceDensity,
    _interfaceDensityName,
  );
  static InterfaceDensity _interfaceDensity(Object? value) =>
      InterfaceDensity.values.where((mode) => mode.name == value).firstOrNull ??
      InterfaceDensity.comfortable;
  static String _interfaceDensityName(InterfaceDensity value) => value.name;

  static const monitoredFolders = Setting<List<String>>(
    'roots',
    _strings,
    _encodeStrings,
  );
  static const excludedFolders = Setting<List<String>>(
    'excludes',
    _strings,
    _encodeStrings,
  );
  static const startupPage = Setting<StartupPage?>(
    'startupPage',
    _startupPage,
    _startupPageName,
  );
  static StartupPage? _startupPage(Object? value) => StartupPage.values
      .where((candidate) => candidate.name == value)
      .firstOrNull;
  static String? _startupPageName(StartupPage? value) => value?.name;

  static const lastOpenedPage = Setting<RememberedPage?>(
    'lastOpenedPage',
    _lastOpenedPage,
    _lastOpenedPageName,
  );
  static RememberedPage? _lastOpenedPage(Object? value) => RememberedPage.values
      .where((candidate) => candidate.name == value)
      .firstOrNull;
  static String? _lastOpenedPageName(RememberedPage? value) => value?.name;

  static const rememberRepositoryFilters = Setting<bool>(
    'rememberRepositoryFilters',
    _enabledByDefault,
    _identity,
  );
  static const repositoryView = Setting<String?>(
    'repositoryView',
    _path,
    _path,
  );
  static const repositoryCredentialFilters = Setting<List<String>>(
    'repositoryCredentialFilters',
    _strings,
    _encodeStrings,
  );

  static const scanOnStartup = Setting<bool>(
    'scanOnStartup',
    _enabledByDefault,
    _identity,
  );
  static const recursive = Setting<bool>(
    'recursive',
    _enabledByDefault,
    _identity,
  );
  static const deepDiscovery = Setting<bool>(
    'deepDiscovery',
    _disabledByDefault,
    _identity,
  );
  static const skipCommonFolders = Setting<bool>(
    'skipCommonDiscoveryDirectories',
    _enabledByDefault,
    _identity,
  );
  static const cloneDestination = Setting<String?>(
    'cloneDestination',
    _path,
    _path,
  );
  static const terminalApp = Setting<String?>('terminalApp', _path, _path);
  static const editorApp = Setting<String?>('editorApp', _path, _path);
  static const cloneTransport = Setting<CloneTransport>(
    'cloneTransport',
    _cloneTransport,
    _cloneTransportName,
  );
  static CloneTransport _cloneTransport(Object? value) =>
      CloneTransport.values.where((mode) => mode.name == value).firstOrNull ??
      CloneTransport.automatic;
  static String _cloneTransportName(CloneTransport value) => value.name;

  static const allowSystemCredentials = Setting<bool>(
    'allowSystemCredentials',
    _enabledByDefault,
    _identity,
  );
  static const gitExecutable = Setting<String?>('gitExecutable', _path, _path);
  static const desktopSetupCompleted = Setting<bool>(
    'desktopSetupCompleted',
    _disabledByDefault,
    _identity,
  );
  static const fetchInterval = Setting<FetchInterval>(
    'backgroundFetchMinutes',
    _fetchInterval,
    _intervalMinutes,
  );
  static FetchInterval _fetchInterval(Object? value) =>
      FetchInterval.values
          .where((interval) => interval.minutes == value)
          .firstOrNull ??
      FetchInterval.fifteenMinutes;
  static int _intervalMinutes(FetchInterval value) => value.minutes;

  static const autoRefreshCatalog = Setting<bool>(
    'autoRefreshCatalog',
    _enabledByDefault,
    _identity,
  );
  static const catalogInterval = Setting<FetchInterval>(
    'catalogRefreshMinutes',
    _catalogInterval,
    _intervalMinutes,
  );
  static FetchInterval _catalogInterval(Object? value) =>
      FetchInterval.values
          .where((interval) => interval.minutes == value)
          .firstOrNull ??
      FetchInterval.thirtyMinutes;

  static const autoCheckUpdates = Setting<bool>(
    'autoCheckUpdates',
    _enabledByDefault,
    _identity,
  );

  static const notificationsEnabled = Setting<bool>(
    'notificationsEnabled',
    _disabledByDefault,
    _identity,
  );
  static const fastForwardPullWhenClean = Setting<bool>(
    'fastForwardPullWhenClean',
    _enabledByDefault,
    _identity,
  );

  static const confirmDirtyPull = Setting<bool>(
    'confirmDirtyPull',
    _enabledByDefault,
    _identity,
  );

  static const fetchOnStartup = Setting<bool>(
    'fetchOnStartup',
    _disabledByDefault,
    _identity,
  );
  static const fetchSelectedOnly = Setting<bool>(
    'fetchSelectedOnly',
    _disabledByDefault,
    _identity,
  );
  static const fetchRepositoryPaths = Setting<List<String>>(
    'fetchRepositoryPaths',
    _strings,
    _encodeStrings,
  );

  static const backgroundFetch = Setting<bool>(
    'backgroundFetch',
    _disabledByDefault,
    _identity,
  );

  static AppAppearance _appearance(Object? value) =>
      AppAppearance.values.where((mode) => mode.name == value).firstOrNull ??
      AppAppearance.system;
  static String _appearanceName(AppAppearance value) => value.name;
  static List<String> _strings(Object? value) => List.unmodifiable({
    if (value is List)
      for (final item in value.whereType<String>())
        if (_path(item) != null) item,
  });
  static List<String> _encodeStrings(List<String> value) => _strings(value);
  static String? _path(Object? value) =>
      value is String && value.trim().isNotEmpty && !value.contains('\u0000')
      ? value
      : null;
  static bool _enabledByDefault(Object? value) => value is bool ? value : true;
  static bool _disabledByDefault(Object? value) =>
      value is bool ? value : false;
  static bool _identity(bool value) => value;
}
