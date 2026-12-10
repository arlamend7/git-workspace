import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/features/settings/about_section.dart';

void main() {
  test('stable release comparisons use numeric version components', () {
    expect(
      workspaceReleaseStatus('1.2.9', 'v1.2.10'),
      'Update available: v1.2.10.',
    );
    expect(workspaceReleaseStatus('v1.2.10', 'v1.2.10'), 'You’re up to date.');
    expect(
      workspaceReleaseStatus('v1.3.0', 'v1.2.10'),
      'This build is newer than v1.2.10.',
    );
    expect(
      workspaceReleaseStatus('', 'v1.2.10'),
      'Latest stable release: v1.2.10.',
    );
    expect(
      workspaceReleaseStatus('1.2.9', null),
      'No stable release information is available.',
    );
  });
}
