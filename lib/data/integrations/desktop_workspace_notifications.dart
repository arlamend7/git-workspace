import 'package:flutter/services.dart';

import '../../domains/settings/workspace_notifications.dart';

class DesktopWorkspaceNotifications implements WorkspaceNotifications {
  const DesktopWorkspaceNotifications();

  static const _channel = MethodChannel(
    'net.devcom.gitWorkspace/notifications',
  );

  @override
  Future<bool> requestPermission() async =>
      await _channel.invokeMethod<bool>('requestPermission') ?? false;

  @override
  Future<void> notifyFetchFailure() =>
      _channel.invokeMethod<void>('fetchFailed');
}
