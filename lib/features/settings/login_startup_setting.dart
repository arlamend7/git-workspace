import 'package:material_ui/material_ui.dart';

import '../../domains/settings/login_startup.dart';
import 'compact_settings_controls.dart';

class LoginStartupSetting extends StatefulWidget {
  const LoginStartupSetting({
    required this.service,
    this.compact = false,
    super.key,
  });

  final LoginStartup service;
  final bool compact;

  @override
  State<LoginStartupSetting> createState() => _LoginStartupSettingState();
}

class _LoginStartupSettingState extends State<LoginStartupSetting> {
  late var _state = _readStatus();
  bool _busy = false;

  Future<LoginStartupStatus> _readStatus() async {
    try {
      return await widget.service.status();
    } catch (_) {
      return LoginStartupStatus.unavailable;
    }
  }

  Future<void> _change(bool enabled) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final result = await widget.service.change(enabled);
      if (mounted) {
        setState(() {
          _state = Future.value(result);
        });
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not change sign-in startup.')),
        );
        setState(() {
          _state = _readStatus();
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openApproval(LoginStartupApproval service) async {
    try {
      await service.openApprovalSettings();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open login item settings.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<LoginStartupStatus>(
    future: _state,
    builder: (context, snapshot) {
      final status = snapshot.data;
      final waiting = snapshot.connectionState != ConnectionState.done;
      final canChange =
          status != null &&
          !waiting &&
          !_busy &&
          status != LoginStartupStatus.unsupported &&
          status != LoginStartupStatus.unavailable;
      return Column(
        children: [
          if (widget.compact)
            CompactSettingsSwitch(
              'Launch at login',
              value:
                  status == LoginStartupStatus.enabled ||
                  status == LoginStartupStatus.approvalRequired,
              onChanged: canChange ? _change : null,
            )
          else
            SwitchListTile(
              title: const Text('Start automatically when I sign in'),
              subtitle: Text(switch (status) {
                null => 'Checking the operating system…',
                LoginStartupStatus.unsupported =>
                  'Unavailable for this installation.',
                LoginStartupStatus.unavailable =>
                  'Could not check the operating system.',
                LoginStartupStatus.approvalRequired =>
                  'Approve Git Workspace in the system login settings.',
                _ => 'Open Git Workspace when you sign in to this device.',
              }),
              value:
                  status == LoginStartupStatus.enabled ||
                  status == LoginStartupStatus.approvalRequired,
              onChanged: canChange ? _change : null,
            ),
          if (status == LoginStartupStatus.approvalRequired)
            if (widget.service case final LoginStartupApproval service)
              TextButton(
                onPressed: _busy ? null : () => _openApproval(service),
                child: const Text('Open login settings'),
              ),
          if (status == LoginStartupStatus.approvalRequired ||
              status == LoginStartupStatus.unavailable)
            TextButton(
              onPressed: waiting || _busy
                  ? null
                  : () => setState(() {
                      _state = _readStatus();
                    }),
              child: const Text('Check sign-in status'),
            ),
        ],
      );
    },
  );
}
