# Publishing Git Workspace

GitHub Pages hosts the landing page. GitHub Releases hosts the versioned desktop downloads and their SHA-256 checksums. The landing page links directly to each platform's package when both files are present in the latest public stable release. Other platform buttons open the repository's Releases page.

| Workflow | Trigger | Result |
| --- | --- | --- |
| [CI](../.github/workflows/ci.yml) | Push or pull request | Analysis, Flutter tests, packaging tests, and a web preview artifact |
| [Desktop release](../.github/workflows/release-desktop.yml) | Owner push changing the version file or release workflow on `main`, or owner dispatch from `main` | Tests and packages all three platforms, then waits for owner approval to attach the files to a draft |
| [Pages](../.github/workflows/pages.yml) | Landing-page changes on `main`, manual dispatch, or a release published, unpublished, or deleted | Deploys the landing page, the available desktop downloads, and the isolated browser demo |

## Enable the site

After the workflow is on GitHub `main`, select **Settings → Pages → Build and deployment → Source → GitHub Actions**. Run **Publish Git Workspace website** from `main` if the first push ran before Pages was enabled. The deployment URL appears in the workflow. The project site is [arlamend7.github.io/git-workspace](https://arlamend7.github.io/git-workspace/). The Pages workflow builds the in-memory browser demo at `/git-workspace/demo/`. CI also uploads it as an artifact.

## Prepare and publish a desktop release

1. As `@arlamend7`, update `pubspec.yaml` on `main` or run **Package a desktop release** from the current tip of `main`. For `version: 0.1.0+1`, the release is `v0.1.0`. Tag pushes do not start builds. A published version is skipped.
2. Verify the commit, CI results and the three build artifacts. In **Actions → Package a desktop release → Review deployments**, approve `desktop-release` to create the draft. This is the only job with permission to write release assets. Open the draft in **Releases** and check its target commit, tag, notes, three packages and three checksums.
3. Verify each checksum, then smoke-test the packaged app without Flutter installed. Use Windows 11 x64, macOS on Apple Silicon and Intel, and a compatible Linux x64 desktop with GTK 3. Check startup, settings persistence, repository discovery, clone, fetch/pull, and branch operations with Git installed. Include a repository path with spaces and verify the missing-Git error.
4. As the owner, select **Publish release** on the verified draft. Published assets and the tag are immutable for new releases. Ship corrections under a new version. Pages redeploys from `main`. Confirm that the three download buttons and **Release notes & checksums** point to the same release.

## Repository settings that enforce this process

These controls live in GitHub Settings. A fork or a new repository needs separate configuration.

- Keep external contributions on forks. [Write access includes release management](https://docs.github.com/en/repositories/releasing-projects-on-github/managing-releases-in-a-repository), even outside Actions. Review installed apps, deploy keys and collaborators before granting access.
- Reserve updates to `main` and creation of all tags for `@arlamend7`. Protect `main` against deletion and force pushes separately, with no bypass. Use [CODEOWNERS](../.github/CODEOWNERS) for all paths. Only the owner can bypass the PR requirement for direct updates.
- In **Environments**, restrict `desktop-release` to the branch `main`, with `@arlamend7` as its sole required reviewer. Allow the owner to approve their own run. In **General → Releases**, enable [release immutability](https://docs.github.com/en/code-security/concepts/supply-chain-security/immutable-releases).
- Keep third-party workflow references pinned to verified commit hashes. The repository and owner IDs in the publishing workflows identify the original project. Revisit them and the ownership rules if the project moves.

| Package | How to open |
| --- | --- |
| `Git-Workspace-Windows-x64.zip` | Extract the complete ZIP and run `git_workspace.exe`. The archive includes the Visual C++ runtime. |
| `Git-Workspace-macOS-universal.dmg` | Open the disk image and copy **Git Workspace.app** into Applications. The build uses ad hoc signing. Developer ID signing and notarization are required for a standard Gatekeeper distribution. |
| `Git-Workspace-Linux-x64.tar.gz` | Extract the complete archive into a folder and run `./git_workspace`. The executable loads the bundled Flutter libraries and data from that folder. |

The direct-distribution macOS Release configuration runs outside the App Sandbox so Git can access user-selected repositories, remote hosts, and system Git and SSH configuration. Any future Mac App Store build needs its own sandbox-compatible design.
