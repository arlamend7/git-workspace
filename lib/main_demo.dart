import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import 'app/workspace_app.dart';
import 'data/demo/demo_repositories.dart';
import 'data/storage/memory_workspace_storage.dart';

Future<void> main() async {
  final demo = DemoRepositories();
  final storage = MemoryWorkspaceStorage();
  await storage.write(
    jsonEncode({
      'version': 1,
      'cloneDestination': '/demo',
      'accounts': [
        {
          'id': 'preview',
          'provider': 'Custom Git',
          'host': 'example.invalid',
          'label': 'Demo account',
          'username': 'demo',
          'method': 'System Git',
        },
      ],
    }),
  );
  runApp(
    WorkspaceApp(
      storage: storage,
      discovery: demo,
      clone: demo.clone,
      branches: demo,
      synchronize: demo,
      demo: true,
    ),
  );
}
