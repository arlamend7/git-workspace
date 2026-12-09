import 'package:material_ui/material_ui.dart';

import 'app/workspace_app.dart';
import 'platform/storage/file_workspace_storage.dart';

void main() => runApp(WorkspaceApp(storage: FileWorkspaceStorage.forDesktop()));
