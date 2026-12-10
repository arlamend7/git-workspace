import 'package:material_ui/material_ui.dart';

import '../features/git_operations/branches.dart';
import '../features/git_operations/synchronize.dart';
import '../features/repositories/clone.dart';
import '../data/repositories/memory_discovery.dart';
import '../domains/repositories/contracts/repository_discovery.dart';
import '../features/settings/folders_section.dart';
import '../domains/storage/contracts/workspace_storage.dart';
import 'workspace_app_state.dart';

class WorkspaceApp extends StatefulWidget {
  const WorkspaceApp({
    this.storage,
    this.clone,
    this.chooseDirectory,
    this.synchronize,
    this.branches,
    this.discovery = const MemoryDiscovery(),
    super.key,
  });

  final WorkspaceStorage? storage;
  final CloneRepository? clone;
  final ChooseDirectory? chooseDirectory;
  final SynchronizeOperations? synchronize;
  final BranchOperations? branches;
  final RepositoryDiscovery discovery;

  @override
  State<WorkspaceApp> createState() => WorkspaceAppState();
}
