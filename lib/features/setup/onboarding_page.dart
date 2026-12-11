import 'package:material_ui/material_ui.dart';

import '../../domains/settings/app_settings.dart';
import '../../domains/settings/login_startup.dart';
import '../../domains/settings/settings_service.dart';
import '../../domains/storage/services/workspace_store.dart';
import '../../shared/themes/workspace_theme.dart';
import '../../shared/widgets/workspace_dropdown.dart';
import '../../shared/widgets/workspace_page.dart';
import '../settings/folders_section.dart';
import '../settings/git_executable_setting.dart';
import 'setup_page.dart';
import 'setup_tools.dart';

enum _Step { welcome, tools, repositories, background, review }

class OnboardingPage extends StatefulWidget {
  const OnboardingPage({
    required this.store,
    required this.tools,
    required this.complete,
    required this.backgroundFetchAvailable,
    this.updateChecksAvailable = false,
    this.loginStartup,
    this.chooseDirectory,
    this.checkGitExecutable,
    super.key,
  });

  final WorkspaceStore store;
  final SetupTools tools;
  final Future<void> Function(void Function(SettingsDraft)) complete;
  final bool backgroundFetchAvailable;
  final bool updateChecksAvailable;
  final LoginStartup? loginStartup;
  final ChooseDirectory? chooseDirectory;
  final CheckGitExecutable? checkGitExecutable;

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  late final _settings = SettingsService(widget.store);
  late var _appearance = _settings.read(AppSettings.appearance);
  late var _destination = _settings.read(AppSettings.cloneDestination);
  late final _roots = _settings.read(AppSettings.monitoredFolders).toSet();
  late var _scan = _settings.read(AppSettings.scanOnStartup);
  late var _fetch = _settings.read(AppSettings.backgroundFetch);
  late var _updates = _settings.read(AppSettings.autoCheckUpdates);
  var _launchAtLogin = false;
  late final Future<LoginStartupStatus> _loginStatus = _readLoginStatus();

  bool get _showBackgroundStep =>
      widget.backgroundFetchAvailable ||
      widget.updateChecksAvailable ||
      widget.loginStartup != null;

  Future<LoginStartupStatus> _readLoginStatus() async {
    try {
      return await widget.loginStartup!.status();
    } catch (_) {
      return LoginStartupStatus.unavailable;
    }
  }

  bool _isRegistered(LoginStartupStatus status) =>
      status == LoginStartupStatus.enabled ||
      status == LoginStartupStatus.approvalRequired;
  var _step = _Step.welcome;
  var _saving = false;
  var _picking = false;

  void _next() => setState(() => _step = _Step.values[_step.index + 1]);
  void _back() => setState(() => _step = _Step.values[_step.index - 1]);

  Future<void> _pick({required bool clone}) async {
    setState(() => _picking = true);
    try {
      final path = await widget.chooseDirectory!();
      if (!mounted || path == null || path.trim().isEmpty) return;
      setState(() {
        if (clone) {
          _destination = path;
        } else {
          _roots.add(path);
        }
      });
    } catch (_) {
      if (mounted) _showError('Could not open the folder picker.');
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  void _showError(String message) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));

  Future<void> _finish() async {
    setState(() => _saving = true);
    final login = widget.loginStartup;
    var registeredBySetup = false;
    try {
      if (login != null && _launchAtLogin) {
        try {
          final previous = await login.status();
          if (!_isRegistered(previous)) {
            final current = await login.change(true);
            registeredBySetup = _isRegistered(current);
            if (!registeredBySetup) {
              if (mounted) _showError('Could not enable sign-in startup.');
              return;
            }
          }
        } catch (_) {
          if (mounted) _showError('Could not enable sign-in startup.');
          return;
        }
      }
      await widget.complete((draft) {
        draft.write(AppSettings.appearance, _appearance);
        draft.write(AppSettings.monitoredFolders, _roots.toList());
        draft.write(AppSettings.cloneDestination, _destination);
        draft.write(AppSettings.scanOnStartup, _scan);
        if (widget.backgroundFetchAvailable) {
          draft.write(AppSettings.backgroundFetch, _fetch);
        }
        if (widget.updateChecksAvailable) {
          draft.write(AppSettings.autoCheckUpdates, _updates);
        }
      });
    } catch (_) {
      var rolledBack = true;
      if (registeredBySetup && login != null) {
        try {
          rolledBack = await login.change(false) == LoginStartupStatus.disabled;
        } catch (_) {
          rolledBack = false;
        }
      }
      if (mounted) {
        _showError(
          rolledBack ? 'Could not save setup. Try again.' : 'Could not save setup. Check the sign-in startup setting on this device.',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final brightness = switch (_appearance) {
      AppAppearance.system => MediaQuery.platformBrightnessOf(context),
      AppAppearance.light => Brightness.light,
      AppAppearance.dark => Brightness.dark,
    };
    if (_step == _Step.tools) {
      return Theme(
        data: workspaceTheme(brightness),
        child: SetupPage(
          tools: widget.tools,
          store: widget.store,
          checkGitExecutable: widget.checkGitExecutable,
          back: _back,
          complete: () async => _next(),
        ),
      );
    }

    final (title, description, controls) = switch (_step) {
      _Step.welcome => (
        'Welcome to Git Workspace',
        'Manage local Git repositories from one place. Workspace data stays on this device. Connecting a hosted account is optional.',
        <Widget>[
          WorkspaceDropdown<AppAppearance>(
            key: ValueKey(_appearance),
            label: 'Appearance',
            value: _appearance,
            options: const {
              AppAppearance.system: 'System',
              AppAppearance.light: 'Light',
              AppAppearance.dark: 'Dark',
            },
            onChanged: (value) {
              if (value != null) setState(() => _appearance = value);
            },
          ),
        ],
      ),
      _Step.repositories => (
        'Repository folders',
        'Choose where to discover repositories or where to start a clone. You can do this later in Settings.',
        <Widget>[
          if (widget.chooseDirectory != null) ...[
            ListTile(
              title: const Text('Default clone destination'),
              subtitle: Text(_destination ?? 'Choose when cloning'),
              trailing: TextButton(
                onPressed: _picking ? null : () => _pick(clone: true),
                child: const Text('Choose folder'),
              ),
            ),
            ListTile(
              title: const Text('Monitored folders'),
              trailing: TextButton(
                onPressed: _picking ? null : () => _pick(clone: false),
                child: const Text('Add folder'),
              ),
            ),
            for (final root in _roots)
              ListTile(
                title: Text(root),
                trailing: IconButton(
                  tooltip: 'Remove $root',
                  onPressed: _picking
                      ? null
                      : () => setState(() => _roots.remove(root)),
                  icon: const Icon(Icons.remove_circle_outline),
                ),
              ),
          ],
          SwitchListTile(
            title: const Text('Scan monitored folders on startup'),
            value: _scan,
            onChanged: (value) => setState(() => _scan = value),
          ),
        ],
      ),
      _Step.background => (
        'Background preferences',
        'Choose which checks Git Workspace can run automatically.',
        <Widget>[
          if (widget.loginStartup != null)
            FutureBuilder<LoginStartupStatus>(
              future: _loginStatus,
              builder: (context, snapshot) {
                final status = snapshot.data;
                final enabled = status != null && _isRegistered(status);
                return SwitchListTile(
                  title: const Text('Start automatically when I sign in'),
                  subtitle: Text(switch (status) {
                    null => 'Checking the operating system…',
                    LoginStartupStatus.unsupported ||
                    LoginStartupStatus.unavailable =>
                      'Unavailable on this device.',
                    LoginStartupStatus.approvalRequired =>
                      'Awaiting approval in system login settings.',
                    LoginStartupStatus.enabled =>
                      'Already enabled on this device.',
                    LoginStartupStatus.disabled =>
                      'Opens Git Workspace when you sign in.',
                  }),
                  value: enabled || _launchAtLogin,
                  onChanged: status == LoginStartupStatus.disabled
                      ? (value) => setState(() => _launchAtLogin = value)
                      : null,
                );
              },
            ),
          if (widget.backgroundFetchAvailable)
            SwitchListTile(
              title: const Text('Enable background fetch'),
              subtitle: const Text(
                'Check remotes for new commits without changing working files.',
              ),
              value: _fetch,
              onChanged: (value) => setState(() => _fetch = value),
            ),
          if (widget.updateChecksAvailable)
            SwitchListTile(
              title: const Text('Check for updates on startup'),
              value: _updates,
              onChanged: (value) => setState(() => _updates = value),
            ),
        ],
      ),
      _Step.review => (
        'Review setup',
        'Review your preferences before opening the workspace.',
        <Widget>[
          ListTile(
            title: const Text('Appearance'),
            subtitle: Text(_appearance.name),
          ),
          ListTile(
            title: const Text('Repository folders'),
            subtitle: Text(
              _roots.isEmpty ? 'No monitored folders' : _roots.join('\n'),
            ),
          ),
          ListTile(
            title: const Text('Default clone destination'),
            subtitle: Text(_destination ?? 'Choose when cloning'),
          ),
          ListTile(
            title: const Text('Startup discovery'),
            subtitle: Text(
              _scan ? 'Scan monitored folders' : 'Restore registered checkouts',
            ),
          ),
          if (_launchAtLogin)
            const ListTile(
              title: Text('Sign-in startup'),
              subtitle: Text('Enable on this device'),
            ),
          if (widget.backgroundFetchAvailable)
            ListTile(
              title: const Text('Background fetch'),
              subtitle: Text(_fetch ? 'Enabled' : 'Off'),
            ),
          if (widget.updateChecksAvailable)
            ListTile(
              title: const Text('Update checks'),
              subtitle: Text(_updates ? 'On startup' : 'Manual'),
            ),
        ],
      ),
      _Step.tools => throw StateError(
        'Desktop tools use the diagnostic screen.',
      ),
    };

    void next() {
      if (_step == _Step.repositories && !_showBackgroundStep) {
        setState(() => _step = _Step.review);
      } else {
        _next();
      }
    }

    void back() {
      if (_step == _Step.review && !_showBackgroundStep) {
        setState(() => _step = _Step.repositories);
      } else {
        _back();
      }
    }

    return Theme(
      data: workspaceTheme(brightness),
      child: Scaffold(
        appBar: AppBar(title: const Text('Desktop setup')),
        body: WorkspacePage(
          children: [
            WorkspacePageHeading(title: title, description: description),
            ...controls,
          ],
        ),
        bottomNavigationBar: SafeArea(
          minimum: const EdgeInsets.all(16),
          child: OverflowBar(
            spacing: 8,
            overflowSpacing: 8,
            children: [
              if (_step != _Step.welcome)
                OutlinedButton(
                  onPressed: _saving || _picking ? null : back,
                  child: const Text('Back'),
                ),
              FilledButton(
                onPressed: _saving || _picking
                    ? null
                    : _step == _Step.review
                    ? _finish
                    : next,
                child: Text(
                  _saving
                      ? 'Saving…'
                      : _step == _Step.review
                      ? 'Finish setup'
                      : 'Continue',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
