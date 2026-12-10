import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/data/git/git_cli.dart';
import 'package:git_workspace/data/integrations/desktop_setup_tools.dart';
import 'package:git_workspace/features/setup/setup_tools.dart';

void main() {
  test(
    'desktop setup probes Git and exposes the native installer actions',
    () async {
      final tools = DesktopSetupTools(const GitCli());
      final result = await tools.check();
      expect(result[SetupTool.git], startsWith('git version '));
      expect(result.containsKey(SetupTool.manager), isTrue);
      expect(result.containsKey(SetupTool.credentialStore), Platform.isLinux);
      expect(tools.canInstall(SetupTool.git), isTrue);
      expect(tools.canInstall(SetupTool.credentialStore), Platform.isLinux);
    },
  );
}
