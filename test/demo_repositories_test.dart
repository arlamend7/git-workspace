import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/data/demo/demo_repositories.dart';
import 'package:git_workspace/domains/repositories/models/clone_request.dart';

void main() {
  test(
    'demo clone, branch and pull affect only the current in-memory session',
    () async {
      final demo = DemoRepositories();
      Future<int> count(DemoRepositories instance) async =>
          (await instance.discover(
            [],
            recursive: true,
            excludes: [],
          )).checkouts.length;
      expect(await count(demo), 2);
      final clone = await demo.clone(
        const CloneRequest(
          url: 'https://example.invalid/team/sample.git',
          destination: '/demo',
        ),
      );
      await demo.createBranch(clone.path, 'feature', 'HEAD', checkout: true);
      expect(
        (await demo.listBranches(clone.path))
            .singleWhere((ref) => ref.isCurrent)
            .name,
        'feature',
      );
      await demo.pull(clone);
      expect(await count(demo), 3);
      expect(await count(DemoRepositories()), 2);
    },
  );
}
