# bsh-rdp-ad-group

The user signs in to a Windows server with **their own Active Directory account and password**.
Britive grants the access by adding the account to a domain group for the checkout window.

On checkout, `bsh` adds the user's AD account to `BSH_GROUPS` and registers a recorded Bridge
checkout with LDAP passthrough: Bridge checks the user's directory password against LDAP and
forwards it to the host. No credential is created. On check-in, `bsh` ends the Bridge checkout,
then removes the group membership.

Prerequisites: the domain group is a member of the host's local `Remote Desktop Users`; Bridge has
LDAP configured (`server.auth.types` and the `ldap` block); the host is domain-joined and has the
ActiveDirectory PowerShell module (`Install-WindowsFeature RSAT-AD-PowerShell`), because the
`ad-*` methods run their PowerShell on `BSH_TARGET_HOST`.

Journey: <https://learn.britive.com/integrations/compute/windows/rdp-with-your-ad-account/>

## Permission variables

| Variable | Value | Notes |
| --- | --- | --- |
| `BSH_USER_EMAIL` | `user.email` | The requesting user's Britive identity. |
| `BSH_TRANSACTION_ID` | `profile.transactionId` | Required for checkout **and** check-in. |
| `BSH_SESSION_DURATION` | `profile.timeout` | Session and account lifetime. |
| `BSH_LOG_LEVEL` | `error` | Britive keeps about 250 characters of a failed script's output; errors only. |
| `BSH_BRIDGE_RECORD_SESSION` | `true` | Record the session. |
| `BSH_BROWSER_ENABLED` / `BSH_NATIVE_ENABLED` | `true` | Offer the browser desktop and native RDP clients. |
| `BSH_BRIDGE_NATIVE_PORT` | `3389` | Bridge's native RDP listener port. |
| `BSH_GROUPS` | `<group name>` | Domain group to join for the checkout. |
| `BSH_NATIVE_AUTH` | `ldap` | |
| `BSH_LDAP_AUTH_PASSTHROUGH` | `true` | |
| `BSH_TARGET_DOMAIN` | `<NETBIOS>` | Domain for the RDP logon. |
| `AD_LOGIN_SUFFIX` | optional | Appended to the email local part (the script derives the AD login). |
| `BSH_AD_USER_ATTR` | `sAMAccountName` (default in the script) | `bsh` looks the account up by this attribute; its own default is `userPrincipalName`. |

Provisioning connection:

| Variable | Value | Notes |
| --- | --- | --- |
| `BSH_TRANSPORT` | `winrm` | How the broker reaches the target. |
| `BSH_TARGET_HOST` | `resource.<host attribute>` | The Windows host. It is also the RDP target, so its RDP certificate name must match (see `bootstrap/rdp-certificates`). |
| `BSH_TRANSPORT_USER` | `<DOMAIN>\svc-britive-broker` | Account the broker provisions with (local admin on the host; for AD methods, rights over the group or account). |
| `BSH_TRANSPORT_PASSWORD` | a secret reference | A secret reference such as `file:///run/secrets/winrm-password`, `env://WINRM_PASSWORD` or a cloud secret manager reference (see the bsh value-references page). Never a literal. |
| `BSH_WINRM_AUTH` | `ntlm` | |
| `BSH_WINRM_CA_CERT_PATH` | path to a CA PEM | WinRM runs over HTTPS (5986) by default. Use this when the host certificate comes from a private CA. |

## How the user connects

Native client: `<bridge-host>:3389`, login `<ad-login>%<target-host>`, the user's AD password.
Browser: open the checkout link and type the AD password when asked.

## Tested with

Britive Bridge 4.0.0 (cluster mode, co-located broker) and bsh 0.3.1, against a Windows
Server 2022 host. The test environment used plain-HTTP WinRM on 5985 with NTLM message
encryption; the HTTPS settings above follow the bsh reference and were not exercised.
Reference: <https://learn.britive.com/integrations/infrastructure/access-broker/bsh/>.
