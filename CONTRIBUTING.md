# Contributing to Git Workspace

Fork the repository, create a branch from `main`, and open a pull request against `arlamend7/git-workspace:main`. Include the problem, what changed, and how you tested it. For a UI change, include a screenshot with account details redacted.

Use the Flutter version in [the setup action](.github/actions/setup-workspace-flutter/action.yml). Run these checks from the project root.

```sh
flutter pub get --enforce-lockfile
flutter analyze --no-pub
flutter test --no-pub
python3 -m unittest discover -s tool
```

Keep credentials, real tokens, and local Git configuration out of tests and logs. Workflows for contributions use read-only access. A maintainer may need to approve the CI run before it starts.

[@arlamend7](https://github.com/arlamend7) reviews all paths, including workflows and the ownership file. Resolve review comments and wait for the web and desktop checks. New code changes dismiss earlier approvals. The owner performs the final merge and [publishes releases](docs/publishing.md).
