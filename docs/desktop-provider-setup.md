# Desktop provider setup

New OAuth and Access Token profiles use HTTPS. Select the separate SSH Key tab to use a local key or agent. Existing profiles with a linked key keep that association. Git Credential Manager (GCM) provides protected storage for browser and token credentials. System Git profiles and SSH-only connections use the Git transport. A successful repository check confirms read access to that repository. An SSH host greeting confirms SSH authentication. Only a provider API can supply an account catalog.

## Desktop coverage

The macOS, Windows and Linux runners share the account editor, provider clients, SSH checks and repository operations. Each computer needs its own sign-in or local SSH key. A Git author name and email do not authenticate a provider account.

| Release target | Managed credential storage | Desktop checks |
| --- | --- | --- |
| macOS Intel and Apple Silicon | Keychain | Check browser callback, notification permission and menu bar actions |
| Windows x64 | Windows Credential Manager | Check Git for Windows SSH tools, folder selection and notification area actions |
| Linux x64 | Secret Service | Check the session bus, keyring, notification service and tray host |

On Linux, closing the window keeps the app running only when the desktop has embedded the tray icon. If the host disappears, the window reopens. Desktop notification delivery depends on system settings. The web preview uses demo data. Android and iOS have no native runners.

## Provider selection

| Provider | Browser sign-in | Token and discovery |
| --- | --- | --- |
| GitHub.com | GCM, no username | User token, authenticated repositories with pagination and SSO status |
| GitHub Enterprise | GCM when the instance allows it | Instance token, Server API v3 or data-resident GHE.com API |
| Azure DevOps | Registered Microsoft Entra client or Azure CLI for all visible organizations, GCM for one organization | Organization and PAT with Code Read |
| Azure DevOps Server | System Git for an existing Windows session | HTTPS collection address and PAT, REST 6.0 |
| GitLab.com | Registered public client preferred, GCM fallback | User token with read_api and read_repository, membership projects |
| GitLab Self-Managed | Instance-specific public client or configured GCM | Same scopes, with the deployment prefix preserved |
| Bitbucket Cloud | GCM | Scoped personal API token with user, workspace and repository read access |
| Bitbucket Data Center | Administrator-configured GCM | Personal HTTP token. Requires the server to expose X-AUSERNAME for identity lookup |
| Codeberg | Registered public client | Personal token with user and repository read access |
| Gitea and Forgejo | Per-instance public client | Server address and personal token with user and repository read access |
| Custom Git | System Git | Full repository URL for HTTPS or SSH. No standard account API |

An OAuth grant must allow profile and repository reads. A Git-only grant may be insufficient. Use the scoped personal token option when the provider or administrator restricts OAuth. The app lists only repositories visible to the authorized identity. Browser and token credentials are scoped to the account. Expired or revoked credentials require **Reauthenticate** from Accounts. The app does not retain OAuth refresh tokens.

## Discover repositories across memberships

- GitHub and GitHub Enterprise include owned, collaborator and organization repositories. GitLab.com and self-managed GitLab include membership projects. Bitbucket Cloud visits each workspace. Bitbucket Data Center requests repositories with read permission.
- Codeberg, Gitea and Forgejo combine the user repository list with repositories from accessible organizations. Grant organization read access to include those memberships. Duplicate entries appear once. When one organization denies access, the app shows a warning and continues with the other memberships.
- For Azure DevOps Services, choose **OAuth** and **Sign in with Microsoft**. Git Workspace uses a configured Entra application first. Otherwise it can use [Azure CLI](https://learn.microsoft.com/cli/azure/install-azure-cli) installed on the desktop. This launches a fresh browser login in a temporary CLI profile and removes that profile after the attempt. Git Workspace stores the verified access token in GCM. Reauthenticate when the token expires.
- The app looks up the signed-in [profile](https://learn.microsoft.com/rest/api/azure/devops/profile/profiles/get) and [organization memberships](https://learn.microsoft.com/rest/api/azure/devops/account/accounts/list), then lists repositories in each organization visible to that identity and tenant. Refresh updates memberships. Choose **Use one organization** to limit discovery or when tenant policy blocks enumeration. Existing single-organization profiles retain their scope. With GCM alone, enter the organization name. Azure PATs still use a named organization. Azure DevOps Server requires the collection address.
- Self-hosted providers still need an instance address. SSH and System Git use the repository URL and do not enumerate memberships.

## Optional browser registrations

Configure a public desktop client on the issuer. Register the exact loopback redirect URI `http://127.0.0.1:47821/callback`. Use authorization code with S256 PKCE. Do not put client secrets in the app, configuration or build arguments.

Set `GIT_WORKSPACE_OAUTH_CLIENTS` in the app process environment or pass it as a Flutter string define when building. Map exact normalized HTTPS installation addresses without trailing slashes to public client IDs. Example for a development shell with placeholder IDs:

```sh
export GIT_WORKSPACE_OAUTH_CLIENTS='{"https://dev.azure.com":"entra-public-id","https://gitlab.com":"gitlab-public-id","https://git.company.example/forge":"forge-public-id"}'
flutter run -d macos
```

- Microsoft Entra uses the organizations authority and the Azure DevOps delegated permission. Configure API access and tenant consent before distribution.
- GitLab requests read_api and read_repository. On Gitea, Codeberg and Forgejo review the effective grants before enabling the client. Some servers grant broader OAuth access than the requested OpenID scopes suggest.
- For preconfigured GitLab Self-Managed or Bitbucket Data Center GCM installations, set `GIT_WORKSPACE_GCM_INSTANCES` in the environment or as a Flutter string define to comma-separated exact server URLs after configuring the provider in GCM. This list enables the button. It does not install server applications or grant permissions.
- SSH-only profiles can check a known GitHub.com, GitLab.com, Bitbucket Cloud or Codeberg host using OpenSSH. Verify and trust the published host key separately. Other hosts and failed greeting checks use a repository URL. Previously saved SSH preferences apply when the catalog reports a matching SSH address. Other entries retain HTTPS.

## Verification

Run `flutter test test/provider_cycle_test.dart test/provider_editor_test.dart test/provider_connections_test.dart`. Tests simulate provider HTTP responses and GCM storage. The PKCE scenarios exercise a real local HTTP callback. Temporary Git repositories supply actual commits for clone, fetch and pull. The test fixtures disable external Git transports for those operations.

Before a release, test each enabled registration with a private repository on Windows, macOS and Linux. Verify consent, cancellation, organization restrictions, catalog pagination, restart, reauthentication, account switching, credential removal and native credential storage. The simulated tests cannot establish tenant permissions or native sign-in success.

See the [provider references](authentication-provider-matrix.md), [GCM configuration](https://github.com/git-ecosystem/git-credential-manager/blob/main/docs/configuration.md), [native OAuth guidance](https://www.rfc-editor.org/rfc/rfc8252), [Microsoft Entra](https://learn.microsoft.com/en-us/azure/devops/integrate/get-started/authentication/entra-oauth), [GitLab](https://docs.gitlab.com/api/oauth2/), [Gitea](https://docs.gitea.com/development/oauth2-provider/) and [Forgejo](https://forgejo.org/docs/latest/user/authentication/oauth2-provider/).
