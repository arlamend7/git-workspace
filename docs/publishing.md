# Publishing Git Workspace

GitHub Pages hosts the landing page. GitHub Releases hosts the versioned desktop downloads and their SHA-256 checksums. The landing page links directly to each platform's package when both files are present in the latest public stable release. Other platform buttons open the repository's Releases page.

| Workflow | Trigger | Result |
| --- | --- | --- |
| [CI](../.github/workflows/ci.yml) | Push or pull request | Analysis, Flutter tests, packaging tests, and a web preview artifact |
| [Desktop release](../.github/workflows/release-desktop.yml) | Release workflow or version changes on `main`, manual dispatch from `main`, or a matching stable tag | Windows x64 ZIP, macOS universal DMG, Linux x64 tar.gz, and their checksums on a draft release |
| [Pages](../.github/workflows/pages.yml) | Landing-page changes on `main`, manual dispatch, or a release published, unpublished, or deleted | Deploys the landing page, the available desktop downloads, and the isolated browser demo |

## Enable the site

After the workflow is on GitHub `main`, select **Settings → Pages → Build and deployment → Source → GitHub Actions**. Run **Publish Git Workspace website** from `main` if the first push ran before Pages was enabled. The deployment URL appears in the workflow. The project site is [arlamend7.github.io/git-workspace](https://arlamend7.github.io/git-workspace/). The Pages workflow builds the in-memory browser demo at `/git-workspace/demo/`. CI also uploads it as an artifact.

## Prepare and publish a desktop release

1. Run CI on the intended `main` commit. Set the version in `pubspec.yaml`. An update to the version or desktop release workflow on `main` starts a build. You can also run it manually from `main` or push a matching tag. For `version: 0.1.0+1`, the release is `v0.1.0`.
2. Wait for **Package a desktop release** to create the draft. Download the three packages and their matching checksums.
3. Verify each checksum, then smoke-test the packaged app without Flutter installed. Use Windows 11 x64, macOS on Apple Silicon and Intel, and a compatible Linux x64 desktop with GTK 3. Check startup, settings persistence, repository discovery, clone, fetch/pull, and branch operations with Git installed. Include a repository path with spaces and verify the missing-Git error.
4. Publish the verified draft. Pages redeploys from `main`. Confirm that the three download buttons and **Release notes & checksums** point to the same release.

| Package | How to open |
| --- | --- |
| `Git-Workspace-Windows-x64.zip` | Extract the complete ZIP and run `git_workspace.exe`. The archive includes the Visual C++ runtime. |
| `Git-Workspace-macOS-universal.dmg` | Open the disk image and copy **Git Workspace.app** into Applications. The build uses ad hoc signing. Developer ID signing and notarization are required for a standard Gatekeeper distribution. |
| `Git-Workspace-Linux-x64.tar.gz` | Extract the complete archive into a folder and run `./git_workspace`. The executable loads the bundled Flutter libraries and data from that folder. |

The direct-distribution macOS Release configuration runs outside the App Sandbox so Git can access user-selected repositories, remote hosts, and system Git and SSH configuration. Any future Mac App Store build needs its own sandbox-compatible design.
