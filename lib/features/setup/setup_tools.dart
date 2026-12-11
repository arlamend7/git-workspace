enum SetupTool {
  git('Git', 'Required to discover local repositories and run Git operations.'),
  manager(
    'Git Credential Manager',
    'Required for GitHub browser sign-in and saving access tokens in Git Workspace.',
  ),
  ssh('OpenSSH', 'Required for SSH keys and SSH remotes.'),
  credentialStore(
    'Linux credential store',
    'Required for Git Credential Manager to save your browser sign-in.',
  );

  const SetupTool(this.label, this.description);
  final String label;
  final String description;
}

typedef SetupStatus = Map<SetupTool, String?>;

abstract interface class SetupTools {
  Future<SetupStatus> check();

  bool canInstall(SetupTool tool);

  /// Waits for the installer, when one can be started directly.
  Future<void> install(SetupTool tool);

  Future<void> openInstructions(SetupTool tool);
}
