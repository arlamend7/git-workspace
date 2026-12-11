enum LoginStartupStatus {
  disabled,
  enabled,
  approvalRequired,
  unsupported,
  unavailable,
}

abstract interface class LoginStartup {
  Future<LoginStartupStatus> status();
  Future<LoginStartupStatus> change(bool enabled);
}

abstract interface class LoginStartupApproval {
  Future<void> openApprovalSettings();
}
