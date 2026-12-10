# Publishing Git Workspace

The landing page is published through GitHub Pages. The Windows ZIP is stored as a versioned GitHub Release asset and linked from the website once the release is public.

| Workflow | Trigger | Result |
| --- | --- | --- |
| [CI](../.github/workflows/ci.yml) | Push or pull request | Analysis, Flutter tests, packaging tests, and a downloadable web preview artifact |
| [Windows release](../.github/workflows/release-windows.yml) | Push a stable `vMAJOR.MINOR.PATCH` tag on a commit reachable from `main` | Windows x64 portable ZIP and matching SHA-256 checksum on a draft release |
| [Pages](../.github/workflows/pages.yml) | Landing-page changes on `main`, manual dispatch, or a release published, unpublished, or deleted | Deploys the landing page with download links for the latest complete stable release |

## Enable the site

After the workflow is on GitHub `main`, select **Settings → Pages → Build and deployment → Source → GitHub Actions**. Run **Publish Git Workspace website** from `main` if the first push ran before Pages was enabled. GitHub should report the deployment URL in the workflow. The expected project site is [arlamend7.github.io/git-workspace](https://arlamend7.github.io/git-workspace/). See [GitHub Pages publishing sources](https://docs.github.com/en/pages/getting-started-with-github-pages/configuring-a-publishing-source-for-your-github-pages-site).

Before the first public Windows release, the site shows **In development**. The web preview is a CI artifact until it has synthetic data and runnable browser controls.

## Prepare and publish a Windows build

1. Run CI on the intended `main` commit. Create and push a version tag matching `pubspec.yaml`. For `version: 0.1.0+1`, the tag is `v0.1.0`.
2. Wait for **Package a Windows release** to create the GitHub draft. Download `Git-Workspace-Windows-x64.zip` and `Git-Workspace-Windows-x64.zip.sha256`.
3. On a clean Windows 11 x64 machine, verify the checksum and extract the entire ZIP into a new folder. Run `git_workspace.exe` and verify startup, settings persistence, local discovery, clone, fetch/pull, and local and remote branch checkout and creation with Git installed. Verify the missing-Git error separately. Test with a path containing spaces and confirm the app runs without Flutter or Visual Studio installed.
4. Record the results, then publish the draft in **Releases**. The Pages workflow redeploys from `main`. Verify that **Download for Windows** opens the versioned ZIP and **Release notes & checksums** opens the same release.

The packaging script includes the executable, Flutter and plugin DLLs, Visual C++ runtime, and application data. It verifies the ZIP and generates the checksum consumed by the draft workflow. See [Flutter's Windows bundle requirements](https://docs.flutter.dev/platform-integration/windows/building).
