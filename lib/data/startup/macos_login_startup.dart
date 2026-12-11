import 'package:flutter/services.dart';

import '../../domains/settings/login_startup.dart';

final class MacLoginStartup implements LoginStartup, LoginStartupApproval {
  const MacLoginStartup();

  static const _channel = MethodChannel('net.devcom.gitWorkspace/loginStartup');

  @override
  Future<LoginStartupStatus> status() => _invoke('status');

  @override
  Future<LoginStartupStatus> change(bool enabled) => _invoke('change', enabled);

  @override
  Future<void> openApprovalSettings() =>
      _channel.invokeMethod<void>('approvalSettings');

  Future<LoginStartupStatus> _invoke(String method, [bool? enabled]) async {
    try {
      final status = await _channel.invokeMethod<String>(method, enabled);
      return LoginStartupStatus.values
              .where((value) => value.name == status)
              .firstOrNull ??
          LoginStartupStatus.unavailable;
    } on MissingPluginException {
      return LoginStartupStatus.unsupported;
    }
  }
}
