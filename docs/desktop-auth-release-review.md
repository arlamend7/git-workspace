# Desktop authentication release review

**Hold release.** No provider and OS combination passed the private repository lifecycle. No push or publication was attempted. Baseline v0.2.6+9 is 09ef664. The local application revision is 2ad7085. The four existing local commits were preserved. The local debug UI reproduced the missing inline sign-in action. The release OAuth failure was not reproduced live.

## What was observed

- The downloaded macOS DMG matched the GitHub release digest `e98285e9cfd3677731d35445e545e9e1470e5f49e22fc1adabb31398e730a42c`. The separately mounted bundle reported 0.2.6+9. Its isolated launch aborted in macOS application registration before Flutter displayed Add Credential. A Launch Services retry returned -10827. These are test session blockers, not evidence of an end-user crash.
- A GitHub editor widget assertion against the tag found one “Use an SSH key for Git operations” checkbox. Its condition included all provider API drafts when SSH was available. The running macOS debug app showed separate tabs and no such checkbox on GitHub OAuth or Access Token. Its exact build revision was unverified and the existing System Git profile was left unchanged.
- A temporary identical provider-level probe ran against both source snapshots. A fake helper returned a cached test identity for get and refused explicit login. The tag accepted the identity without requesting explicit login. The checkout rejected the attempt. This demonstrates a cached-identity risk, not the cause of a particular live failure. The temporary comparison used 49e67de for the checkout. The permanent command test checks login, read, erase and cancellation using a fake executable.
- The checkout uses an isolated forced GitHub browser login. Other GCM browser paths still call get with a stable login namespace. Test native account selection and removal there. The checkout now explains missing instance registration and checks GCM availability before offering the inline sign-in action. A version check cannot establish tenant permissions, native storage readiness or helper compatibility. The release workflow has no explicit OAuth client map. Do not infer that a visible OAuth button means the local helper or organization is configured.
- The macOS release rebuild stopped when SwiftPM could not apply its sandbox. Windows and Linux sessions were unavailable. No authorized Azure organization, private repository, second test identity or hosted test instance was supplied. A GitHub profile address alone does not identify a disposable repository.

## How to read the matrix

Each row describes a packaged run. Blocked means the listed setup could not be exercised end to end. The checkout revision identifies the source under review, not a successfully rebuilt installer. No live authorization, private reads, writes or clean restart were verified. No real credentials were entered. Real log, keychain and remote URL hygiene remains unverified.

- Onboarding reuses AccountEditor. The desktop setup check for Git and GCM does not establish provider consent. Managed HTTPS credentials require working Git, GCM and OS storage (Keychain, Windows Credential Manager or Linux Secret Service). Linux needs a working session keyring. Token rows require provider-issued grants for identity, listing and Git read. Write access is separate.
- OAuth and Access Token use the provider API for identity and catalog and normally HTTPS for Git. Existing linked SSH keys may still select SSH. Confirm the actual remote and principal separately. SSH Key uses OpenSSH with a trusted host and authorized identity. Known public hosts may support a greeting check. Test a private repository even after a greeting succeeds. System Git uses an existing helper or session. A legacy GitHub System Git profile has an additional API path. A local folder scan neither lists private hosted repositories nor validates credentials.
- An exact issuer registration means a public client in GIT_WORKSPACE_OAUTH_CLIENTS with the callback http://127.0.0.1:47821/callback. A configured self-hosted GCM integration also requires GIT_WORKSPACE_GCM_INSTANCES. A list entry alone does not configure the server.
- No Git push implementation was found in the app. Sync fetches and pulls. An external CLI push would test something different.

| Provider | Auth method | OS | Tested build/commit | Status | Evidence or blocker |
|---|---|---|---|---|---|
| GitHub.com | OAuth | macOS | 2ad7085 | Blocked | Clean launch blocked. GCM browser, no username required for new OAuth |
| GitHub.com | OAuth | Windows x64 | 2ad7085 | Blocked | No Windows session. GCM browser, no username required for new OAuth |
| GitHub.com | OAuth | Linux x64 | 2ad7085 | Blocked | No Linux session. GCM browser, no username required for new OAuth |
| GitHub.com | Access Token | macOS | 2ad7085 | Blocked | Clean launch blocked. PAT with repository access |
| GitHub.com | Access Token | Windows x64 | 2ad7085 | Blocked | No Windows session. PAT with repository access |
| GitHub.com | Access Token | Linux x64 | 2ad7085 | Blocked | No Linux session. PAT with repository access |
| GitHub.com | SSH Key | macOS | 2ad7085 | Blocked | Clean launch blocked. Authorized key and private SSH URL. Verify server support and port |
| GitHub.com | SSH Key | Windows x64 | 2ad7085 | Blocked | No Windows session. Authorized key and private SSH URL. Verify server support and port |
| GitHub.com | SSH Key | Linux x64 | 2ad7085 | Blocked | No Linux session. Authorized key and private SSH URL. Verify server support and port |
| GitHub.com | System Git | macOS | 2ad7085 | Blocked | Clean launch blocked. Legacy profile only. Verify helper identity and API separately |
| GitHub.com | System Git | Windows x64 | 2ad7085 | Blocked | No Windows session. Legacy profile only. Verify helper identity and API separately |
| GitHub.com | System Git | Linux x64 | 2ad7085 | Blocked | No Linux session. Legacy profile only. Verify helper identity and API separately |
| Azure DevOps | OAuth | macOS | 2ad7085 | Blocked | Clean launch blocked. GCM with organization or registered Entra client for organization lookup |
| Azure DevOps | OAuth | Windows x64 | 2ad7085 | Blocked | No Windows session. GCM with organization or registered Entra client for organization lookup |
| Azure DevOps | OAuth | Linux x64 | 2ad7085 | Blocked | No Linux session. GCM with organization or registered Entra client for organization lookup |
| Azure DevOps | Access Token | macOS | 2ad7085 | Blocked | Clean launch blocked. Organization and Code Read PAT |
| Azure DevOps | Access Token | Windows x64 | 2ad7085 | Blocked | No Windows session. Organization and Code Read PAT |
| Azure DevOps | Access Token | Linux x64 | 2ad7085 | Blocked | No Linux session. Organization and Code Read PAT |
| Azure DevOps | SSH Key | macOS | 2ad7085 | Blocked | Clean launch blocked. Authorized key and private SSH URL. Verify server support and port |
| Azure DevOps | SSH Key | Windows x64 | 2ad7085 | Blocked | No Windows session. Authorized key and private SSH URL. Verify server support and port |
| Azure DevOps | SSH Key | Linux x64 | 2ad7085 | Blocked | No Linux session. Authorized key and private SSH URL. Verify server support and port |
| Azure DevOps | System Git | macOS | 2ad7085 | Not supported | No new System Git tab by default |
| Azure DevOps | System Git | Windows x64 | 2ad7085 | Not supported | No new System Git tab by default |
| Azure DevOps | System Git | Linux x64 | 2ad7085 | Not supported | No new System Git tab by default |
| GitHub Enterprise | OAuth | macOS | 2ad7085 | Blocked | Clean launch blocked. Instance and GCM browser support |
| GitHub Enterprise | OAuth | Windows x64 | 2ad7085 | Blocked | No Windows session. Instance and GCM browser support |
| GitHub Enterprise | OAuth | Linux x64 | 2ad7085 | Blocked | No Linux session. Instance and GCM browser support |
| GitHub Enterprise | Access Token | macOS | 2ad7085 | Blocked | Clean launch blocked. Instance and PAT |
| GitHub Enterprise | Access Token | Windows x64 | 2ad7085 | Blocked | No Windows session. Instance and PAT |
| GitHub Enterprise | Access Token | Linux x64 | 2ad7085 | Blocked | No Linux session. Instance and PAT |
| GitHub Enterprise | SSH Key | macOS | 2ad7085 | Blocked | Clean launch blocked. Authorized key and private SSH URL. Verify server support and port |
| GitHub Enterprise | SSH Key | Windows x64 | 2ad7085 | Blocked | No Windows session. Authorized key and private SSH URL. Verify server support and port |
| GitHub Enterprise | SSH Key | Linux x64 | 2ad7085 | Blocked | No Linux session. Authorized key and private SSH URL. Verify server support and port |
| GitHub Enterprise | System Git | macOS | 2ad7085 | Blocked | Clean launch blocked. Instance and configured helper |
| GitHub Enterprise | System Git | Windows x64 | 2ad7085 | Blocked | No Windows session. Instance and configured helper |
| GitHub Enterprise | System Git | Linux x64 | 2ad7085 | Blocked | No Linux session. Instance and configured helper |
| Azure DevOps Server | OAuth | macOS | 2ad7085 | Not supported | No adapter for this method |
| Azure DevOps Server | OAuth | Windows x64 | 2ad7085 | Not supported | No adapter for this method |
| Azure DevOps Server | OAuth | Linux x64 | 2ad7085 | Not supported | No adapter for this method |
| Azure DevOps Server | Access Token | macOS | 2ad7085 | Blocked | Clean launch blocked. Collection URL and PAT |
| Azure DevOps Server | Access Token | Windows x64 | 2ad7085 | Blocked | No Windows session. Collection URL and PAT |
| Azure DevOps Server | Access Token | Linux x64 | 2ad7085 | Blocked | No Linux session. Collection URL and PAT |
| Azure DevOps Server | SSH Key | macOS | 2ad7085 | Blocked | Clean launch blocked. Authorized key and private SSH URL. Verify server support and port |
| Azure DevOps Server | SSH Key | Windows x64 | 2ad7085 | Blocked | No Windows session. Authorized key and private SSH URL. Verify server support and port |
| Azure DevOps Server | SSH Key | Linux x64 | 2ad7085 | Blocked | No Linux session. Authorized key and private SSH URL. Verify server support and port |
| Azure DevOps Server | System Git | macOS | 2ad7085 | Blocked | Clean launch blocked. Configured collection and existing Git session. Windows integrated auth depends on the host |
| Azure DevOps Server | System Git | Windows x64 | 2ad7085 | Blocked | No Windows session. Configured collection and existing Git session. Windows integrated auth depends on the host |
| Azure DevOps Server | System Git | Linux x64 | 2ad7085 | Blocked | No Linux session. Configured collection and existing Git session. Windows integrated auth depends on the host |
| GitLab.com | OAuth | macOS | 2ad7085 | Blocked | Clean launch blocked. GCM or registered PKCE client |
| GitLab.com | OAuth | Windows x64 | 2ad7085 | Blocked | No Windows session. GCM or registered PKCE client |
| GitLab.com | OAuth | Linux x64 | 2ad7085 | Blocked | No Linux session. GCM or registered PKCE client |
| GitLab.com | Access Token | macOS | 2ad7085 | Blocked | Clean launch blocked. read_api and read_repository |
| GitLab.com | Access Token | Windows x64 | 2ad7085 | Blocked | No Windows session. read_api and read_repository |
| GitLab.com | Access Token | Linux x64 | 2ad7085 | Blocked | No Linux session. read_api and read_repository |
| GitLab.com | SSH Key | macOS | 2ad7085 | Blocked | Clean launch blocked. Authorized key and private SSH URL. Verify server support and port |
| GitLab.com | SSH Key | Windows x64 | 2ad7085 | Blocked | No Windows session. Authorized key and private SSH URL. Verify server support and port |
| GitLab.com | SSH Key | Linux x64 | 2ad7085 | Blocked | No Linux session. Authorized key and private SSH URL. Verify server support and port |
| GitLab.com | System Git | macOS | 2ad7085 | Not supported | No new System Git tab by default |
| GitLab.com | System Git | Windows x64 | 2ad7085 | Not supported | No new System Git tab by default |
| GitLab.com | System Git | Linux x64 | 2ad7085 | Not supported | No new System Git tab by default |
| GitLab Self-Managed | OAuth | macOS | 2ad7085 | Blocked | Clean launch blocked. Exact issuer registration or configured instance GCM |
| GitLab Self-Managed | OAuth | Windows x64 | 2ad7085 | Blocked | No Windows session. Exact issuer registration or configured instance GCM |
| GitLab Self-Managed | OAuth | Linux x64 | 2ad7085 | Blocked | No Linux session. Exact issuer registration or configured instance GCM |
| GitLab Self-Managed | Access Token | macOS | 2ad7085 | Blocked | Clean launch blocked. Instance and read_api plus read_repository |
| GitLab Self-Managed | Access Token | Windows x64 | 2ad7085 | Blocked | No Windows session. Instance and read_api plus read_repository |
| GitLab Self-Managed | Access Token | Linux x64 | 2ad7085 | Blocked | No Linux session. Instance and read_api plus read_repository |
| GitLab Self-Managed | SSH Key | macOS | 2ad7085 | Blocked | Clean launch blocked. Authorized key and private SSH URL. Verify server support and port |
| GitLab Self-Managed | SSH Key | Windows x64 | 2ad7085 | Blocked | No Windows session. Authorized key and private SSH URL. Verify server support and port |
| GitLab Self-Managed | SSH Key | Linux x64 | 2ad7085 | Blocked | No Linux session. Authorized key and private SSH URL. Verify server support and port |
| GitLab Self-Managed | System Git | macOS | 2ad7085 | Blocked | Clean launch blocked. Instance and configured helper |
| GitLab Self-Managed | System Git | Windows x64 | 2ad7085 | Blocked | No Windows session. Instance and configured helper |
| GitLab Self-Managed | System Git | Linux x64 | 2ad7085 | Blocked | No Linux session. Instance and configured helper |
| Bitbucket Cloud | OAuth | macOS | 2ad7085 | Blocked | Clean launch blocked. GCM OAuth |
| Bitbucket Cloud | OAuth | Windows x64 | 2ad7085 | Blocked | No Windows session. GCM OAuth |
| Bitbucket Cloud | OAuth | Linux x64 | 2ad7085 | Blocked | No Linux session. GCM OAuth |
| Bitbucket Cloud | Access Token | macOS | 2ad7085 | Blocked | Clean launch blocked. Scoped user, workspace and repository API token |
| Bitbucket Cloud | Access Token | Windows x64 | 2ad7085 | Blocked | No Windows session. Scoped user, workspace and repository API token |
| Bitbucket Cloud | Access Token | Linux x64 | 2ad7085 | Blocked | No Linux session. Scoped user, workspace and repository API token |
| Bitbucket Cloud | SSH Key | macOS | 2ad7085 | Blocked | Clean launch blocked. Authorized key and private SSH URL. Verify server support and port |
| Bitbucket Cloud | SSH Key | Windows x64 | 2ad7085 | Blocked | No Windows session. Authorized key and private SSH URL. Verify server support and port |
| Bitbucket Cloud | SSH Key | Linux x64 | 2ad7085 | Blocked | No Linux session. Authorized key and private SSH URL. Verify server support and port |
| Bitbucket Cloud | System Git | macOS | 2ad7085 | Not supported | No new System Git tab by default |
| Bitbucket Cloud | System Git | Windows x64 | 2ad7085 | Not supported | No new System Git tab by default |
| Bitbucket Cloud | System Git | Linux x64 | 2ad7085 | Not supported | No new System Git tab by default |
| Bitbucket Data Center | OAuth | macOS | 2ad7085 | Blocked | Clean launch blocked. Configured instance GCM. Confirm server OAuth and identity header |
| Bitbucket Data Center | OAuth | Windows x64 | 2ad7085 | Blocked | No Windows session. Configured instance GCM. Confirm server OAuth and identity header |
| Bitbucket Data Center | OAuth | Linux x64 | 2ad7085 | Blocked | No Linux session. Configured instance GCM. Confirm server OAuth and identity header |
| Bitbucket Data Center | Access Token | macOS | 2ad7085 | Blocked | Clean launch blocked. Personal HTTP token and X-AUSERNAME identity header |
| Bitbucket Data Center | Access Token | Windows x64 | 2ad7085 | Blocked | No Windows session. Personal HTTP token and X-AUSERNAME identity header |
| Bitbucket Data Center | Access Token | Linux x64 | 2ad7085 | Blocked | No Linux session. Personal HTTP token and X-AUSERNAME identity header |
| Bitbucket Data Center | SSH Key | macOS | 2ad7085 | Blocked | Clean launch blocked. Authorized key and private SSH URL. Verify server support and port |
| Bitbucket Data Center | SSH Key | Windows x64 | 2ad7085 | Blocked | No Windows session. Authorized key and private SSH URL. Verify server support and port |
| Bitbucket Data Center | SSH Key | Linux x64 | 2ad7085 | Blocked | No Linux session. Authorized key and private SSH URL. Verify server support and port |
| Bitbucket Data Center | System Git | macOS | 2ad7085 | Blocked | Clean launch blocked. Instance and configured helper |
| Bitbucket Data Center | System Git | Windows x64 | 2ad7085 | Blocked | No Windows session. Instance and configured helper |
| Bitbucket Data Center | System Git | Linux x64 | 2ad7085 | Blocked | No Linux session. Instance and configured helper |
| Codeberg | OAuth | macOS | 2ad7085 | Blocked | Clean launch blocked. Exact issuer registration |
| Codeberg | OAuth | Windows x64 | 2ad7085 | Blocked | No Windows session. Exact issuer registration |
| Codeberg | OAuth | Linux x64 | 2ad7085 | Blocked | No Linux session. Exact issuer registration |
| Codeberg | Access Token | macOS | 2ad7085 | Blocked | Clean launch blocked. User and repository token |
| Codeberg | Access Token | Windows x64 | 2ad7085 | Blocked | No Windows session. User and repository token |
| Codeberg | Access Token | Linux x64 | 2ad7085 | Blocked | No Linux session. User and repository token |
| Codeberg | SSH Key | macOS | 2ad7085 | Blocked | Clean launch blocked. Authorized key and private SSH URL. Verify server support and port |
| Codeberg | SSH Key | Windows x64 | 2ad7085 | Blocked | No Windows session. Authorized key and private SSH URL. Verify server support and port |
| Codeberg | SSH Key | Linux x64 | 2ad7085 | Blocked | No Linux session. Authorized key and private SSH URL. Verify server support and port |
| Codeberg | System Git | macOS | 2ad7085 | Blocked | Clean launch blocked. System helper when OAuth is unconfigured |
| Codeberg | System Git | Windows x64 | 2ad7085 | Blocked | No Windows session. System helper when OAuth is unconfigured |
| Codeberg | System Git | Linux x64 | 2ad7085 | Blocked | No Linux session. System helper when OAuth is unconfigured |
| Gitea | OAuth | macOS | 2ad7085 | Blocked | Clean launch blocked. Exact issuer registration |
| Gitea | OAuth | Windows x64 | 2ad7085 | Blocked | No Windows session. Exact issuer registration |
| Gitea | OAuth | Linux x64 | 2ad7085 | Blocked | No Linux session. Exact issuer registration |
| Gitea | Access Token | macOS | 2ad7085 | Blocked | Clean launch blocked. Instance and user/repository token |
| Gitea | Access Token | Windows x64 | 2ad7085 | Blocked | No Windows session. Instance and user/repository token |
| Gitea | Access Token | Linux x64 | 2ad7085 | Blocked | No Linux session. Instance and user/repository token |
| Gitea | SSH Key | macOS | 2ad7085 | Blocked | Clean launch blocked. Authorized key and private SSH URL. Verify server support and port |
| Gitea | SSH Key | Windows x64 | 2ad7085 | Blocked | No Windows session. Authorized key and private SSH URL. Verify server support and port |
| Gitea | SSH Key | Linux x64 | 2ad7085 | Blocked | No Linux session. Authorized key and private SSH URL. Verify server support and port |
| Gitea | System Git | macOS | 2ad7085 | Blocked | Clean launch blocked. Instance and configured helper |
| Gitea | System Git | Windows x64 | 2ad7085 | Blocked | No Windows session. Instance and configured helper |
| Gitea | System Git | Linux x64 | 2ad7085 | Blocked | No Linux session. Instance and configured helper |
| Forgejo | OAuth | macOS | 2ad7085 | Blocked | Clean launch blocked. Exact issuer registration |
| Forgejo | OAuth | Windows x64 | 2ad7085 | Blocked | No Windows session. Exact issuer registration |
| Forgejo | OAuth | Linux x64 | 2ad7085 | Blocked | No Linux session. Exact issuer registration |
| Forgejo | Access Token | macOS | 2ad7085 | Blocked | Clean launch blocked. Instance and user/repository token |
| Forgejo | Access Token | Windows x64 | 2ad7085 | Blocked | No Windows session. Instance and user/repository token |
| Forgejo | Access Token | Linux x64 | 2ad7085 | Blocked | No Linux session. Instance and user/repository token |
| Forgejo | SSH Key | macOS | 2ad7085 | Blocked | Clean launch blocked. Authorized key and private SSH URL. Verify server support and port |
| Forgejo | SSH Key | Windows x64 | 2ad7085 | Blocked | No Windows session. Authorized key and private SSH URL. Verify server support and port |
| Forgejo | SSH Key | Linux x64 | 2ad7085 | Blocked | No Linux session. Authorized key and private SSH URL. Verify server support and port |
| Forgejo | System Git | macOS | 2ad7085 | Blocked | Clean launch blocked. Instance and configured helper |
| Forgejo | System Git | Windows x64 | 2ad7085 | Blocked | No Windows session. Instance and configured helper |
| Forgejo | System Git | Linux x64 | 2ad7085 | Blocked | No Linux session. Instance and configured helper |
| Custom Git | OAuth | macOS | 2ad7085 | Not supported | No adapter for this method |
| Custom Git | OAuth | Windows x64 | 2ad7085 | Not supported | No adapter for this method |
| Custom Git | OAuth | Linux x64 | 2ad7085 | Not supported | No adapter for this method |
| Custom Git | Access Token | macOS | 2ad7085 | Not supported | No adapter for this method |
| Custom Git | Access Token | Windows x64 | 2ad7085 | Not supported | No adapter for this method |
| Custom Git | Access Token | Linux x64 | 2ad7085 | Not supported | No adapter for this method |
| Custom Git | SSH Key | macOS | 2ad7085 | Blocked | Clean launch blocked. Authorized key and private SSH URL. Verify server support and port |
| Custom Git | SSH Key | Windows x64 | 2ad7085 | Blocked | No Windows session. Authorized key and private SSH URL. Verify server support and port |
| Custom Git | SSH Key | Linux x64 | 2ad7085 | Blocked | No Linux session. Authorized key and private SSH URL. Verify server support and port |
| Custom Git | System Git | macOS | 2ad7085 | Blocked | Clean launch blocked. Exact HTTPS repository and configured helper |
| Custom Git | System Git | Windows x64 | 2ad7085 | Blocked | No Windows session. Exact HTTPS repository and configured helper |
| Custom Git | System Git | Linux x64 | 2ad7085 | Blocked | No Linux session. Exact HTTPS repository and configured helper |
| All providers | SSH-only account-wide catalog | All three | 2ad7085 | Not supported | No API grant from a key |
| All providers | In-app push | All three | 2ad7085 | Not supported | No Git push command or action |
| GitHub.com | OAuth and SSH UI | macOS | v0.2.6+9 | Blocked | No clean release window |
| GitHub.com | OAuth cancellation and SSH checkbox | macOS | 09ef664 vs 49e67de | Automated only | Tag accepted cached identity and showed checkbox. Checkout rejected cancellation and hid checkbox |
| All presets | Shared editor and provider tests | macOS | 2ad7085 | Automated only | Fixtures and local repositories only. No native provider proof |

## Inline sign-in follow-up

The running macOS debug build showed only instructions in the OAuth panel and a footer action. The production editor only rendered an inline action for implementations without browser capabilities. A test first found zero inline GitHub sign-in buttons. Commit 5d8d085 moved the action into the panel. Commit 2ad7085 added setup guidance. The editor tests tap the inline link and check the simulated repository catalog. No working packaged rebuild was available to repeat those taps against a real provider.

## Regression evidence and remaining checks

All 217 Flutter tests passed on the checkout. Static analysis was clean. Seven packaging tests passed. Sixteen visual test cases passed using fixtures. The provider suites exercise simulated consent denial, expired credentials, identity mismatch, removal, two-account isolation, organization matching, SSH routing and missing registration. SSH transport is substituted in those tests. None prove a native key, actual consent, remote write or credential persistence.

For each blocked row start with an isolated OS user and clean credential store. Capture only build ID, pseudonymous account and repository IDs, transport, private visibility, before and after commit IDs and verified remote branch head. Verify Add Credential and onboarding agree, private catalog where applicable, clone, independent remote change, fetch, pull, restart, repeat private read and confirm unchanged default. Test cancellation, denied grants, revocation, wrong organization and account, missing keys, recovery, switching and removal. Check for unexpected fallback and redact all logs. Do not count a public clone, browser launch or simulated backend. Keep any authorized external push distinct from the missing app action.

See [provider references](authentication-provider-matrix.md) and [desktop configuration](desktop-provider-setup.md). Official documentation describes provider capabilities, not test results.
