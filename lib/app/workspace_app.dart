import 'package:material_ui/material_ui.dart';
import 'package:route_definer/material.dart';

import '../routes/app_routes.dart';

class WorkspaceApp extends StatefulWidget {
  const WorkspaceApp({super.key});

  @override
  State<WorkspaceApp> createState() => _WorkspaceAppState();
}

class _WorkspaceAppState extends State<WorkspaceApp> {
  late final _router = buildRoutes(
    (_, tab) => WorkspaceShell(
      tab: tab,
      child: Center(child: Text(tab.label)),
    ),
  );

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp.router(
    title: 'Git Workspace',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xfff19148)),
    ),
    darkTheme: ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xfff19148),
        brightness: Brightness.dark,
      ),
    ),
    routerConfig: _router.config,
  );
}

class WorkspaceShell extends StatelessWidget {
  const WorkspaceShell({required this.tab, required this.child, super.key});

  final WorkspaceTab tab;
  final Widget child;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Git Workspace')),
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NavigationBar(
          selectedIndex: tab.index,
          onDestinationSelected: (index) {
            if (index != tab.index) {
              RouteDefinerRouter.of(context)
                  .go(WorkspaceTab.values[index].path);
            }
          },
          destinations: [
            for (final section in WorkspaceTab.values)
              NavigationDestination(
                icon: Icon(section.icon),
                label: section.label,
              ),
          ],
        ),
        Expanded(child: child),
      ],
    ),
  );
}
