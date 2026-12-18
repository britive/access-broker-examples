# bsh-rdp-ad-enable-account

A separate admin account (convention: the user's login plus a suffix, for example `jdoe-a`) stays
**disabled** and is enabled only while a checkout is active.

On checkout, `bsh` enables the account and registers a recorded Bridge checkout with LDAP
passthrough: the user types the admin account's own password at connect time and Bridge forwards
it. On check-in, `bsh` ends the Bridge checkout, then disables the account.

The user knows the admin account's password; the control is that the account does not work outside
a checkout. Use `bsh-rdp-ad-rotate-password` when nobody should know it.

Prerequisites: as `bsh-rdp-ad-group`, plus the admin accounts exist, are disabled, and hold the
needed group memberships already.

Journey: <https://learn.britive.com/integrations/compute/windows/admin-account-on-demand/>

## Permission variables

Same as `bsh-rdp-ad-group`, except `BSH_GROUPS` is not used and `AD_LOGIN_SUFFIX` is required
(for example `-a`): the admin account name is the email local part plus the suffix.

| Variable | Value | Notes |
| --- | --- | --- |
| `BSH_USER_EMAIL` | `user.email` | The requesting user's Britive identity. |
| `BSH_TRANSACTION_ID` | `profile.transactionId` | Required for checkout **and** check-in. |
| `BSH_SESSION_DURATION` | `profile.timeout` | Session and account lifetime. |
| `BSH_LOG_LEVEL` | `error` | Britive keeps about 250 characters of a failed script's output; errors only. |
| `BSH_BRIDGE_RECORD_SESSION` | `true` | Record the session. |
| `BSH_BROWSER_ENABLED` / `BSH_NATIVE_ENABLED` | `true` | Offer the browser desktop and native RDP clients. |
| `BSH_BRIDGE_NATIVE_PORT` | `3389` | Bridge's native RDP listener port. |
| `BSH_NATIVE_AUTH` | `ldap` | |
| `BSH_LDAP_AUTH_PASSTHROUGH` | `true` | |
| `BSH_TARGET_DOMAIN` | `<NETBIOS>` | |

Provisioning connection:

| Variable | Value | Notes |
| --- | --- | --- |
| `BSH_TRANSPORT` | `winrm` | How the broker reaches the target. |
| `BSH_TARGET_HOST` | `resource.<host attribute>` | The Windows host. It is also the RDP target, so its RDP certificate name must match (see `bootstrap/rdp-certificates`). |
| `BSH_TRANSPORT_USER` | `<DOMAIN>\svc-britive-broker` | Account the broker provisions with (local admin on the host; for AD methods, rights over the group or account). |
| `BSH_TRANSPORT_PASSWORD` | a secret reference | A secret reference such as `file:///run/secrets/winrm-password`, `env://WINRM_PASSWORD` or a cloud secret manager reference (see the bsh value-references page). Never a literal. |
| `BSH_WINRM_AUTH` | `ntlm` | |
| `BSH_WINRM_CA_CERT_PATH` | path to a CA PEM | WinRM runs over HTTPS (5986) by default. Use this when the host certificate comes from a private CA. |

## Tested with

Britive Bridge 4.0.0 (cluster mode, co-located broker) and bsh 0.3.1, against a Windows
Server 2022 host. The test environment used plain-HTTP WinRM on 5985 with NTLM message
encryption; the HTTPS settings above follow the bsh reference and were not exercised.
Reference: <https://learn.britive.com/integrations/infrastructure/access-broker/bsh/>.
