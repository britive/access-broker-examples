# bsh-rdp-ephemeral-user

Just-in-time RDP to a Windows server through Britive Bridge, with a temporary local account.

On checkout, `bsh` creates a local account with a generated password, adds it to
`Remote Desktop Users`, and registers a recorded Bridge checkout that holds the password.
The user never sees it. The user opens the browser desktop or connects with a native RDP
client and signs in to Bridge with their Bridge password.

On check-in, `bsh` ends the Bridge checkout first, then disables the account
(`BSH_DELETE_USER=true` deletes it instead).

Journey: <https://learn.britive.com/integrations/compute/windows/rdp-via-bridge/>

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
| `BSH_NATIVE_AUTH` | `bridge_credentials` | Native clients sign in with the Bridge password. |
| `BSH_BRIDGE_AUTH_PASSWORD` | `user.bridge_password` | Generated and returned when the user has none. |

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

- Browser: open the link in the checkout response.
- Native client: connect to `<bridge-host>:3389` with the login `<email>%<target-host>` and the Bridge password.

## Tested with

Britive Bridge 4.0.0 (cluster mode, co-located broker) and bsh 0.3.1, against a Windows
Server 2022 host. The test environment used plain-HTTP WinRM on 5985 with NTLM message
encryption; the HTTPS settings above follow the bsh reference and were not exercised.
Reference: <https://learn.britive.com/integrations/infrastructure/access-broker/bsh/>.
