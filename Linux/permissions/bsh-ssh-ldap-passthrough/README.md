# bsh-ssh-ldap-passthrough

The user signs in to a Linux server through Bridge with **their own directory password**. Britive
provisions nothing on the server.

On checkout, `bsh` registers a recorded Bridge checkout with LDAP passthrough: Bridge checks the
user's directory password against LDAP and forwards it to the server's SSH service. When a shell
transport is available, `bsh` first verifies that the account exists. On check-in, `bsh` ends the
Bridge checkout, which is the whole revocation.

Prerequisites: Bridge has LDAP configured (`server.auth.types` and the `ldap` block); the Linux
server authenticates SSH logins against the same directory (SSSD, PAM LDAP or similar) and has
`PasswordAuthentication` enabled.

Journey: <https://learn.britive.com/integrations/compute/linux/sign-in-with-your-directory-password/>

## Permission variables

| Variable | Value | Notes |
| --- | --- | --- |
| `BSH_USER_EMAIL` | `user.email` | The requesting user's Britive identity. |
| `BSH_TRANSACTION_ID` | `profile.transactionId` | Required for checkout **and** check-in. |
| `BSH_SESSION_DURATION` | `profile.timeout` | Session length. |
| `BSH_LOG_LEVEL` | `error` | Britive keeps about 250 characters of a failed script's output; errors only. |
| `BSH_BRIDGE_RECORD_SESSION` | `true` | Record the session. |
| `BSH_BROWSER_ENABLED` / `BSH_NATIVE_ENABLED` | `true` | Offer the browser terminal and native `ssh`. |
| `BSH_NATIVE_AUTH` | `ldap` | |
| `BSH_LDAP_AUTH_PASSTHROUGH` | `true` | Must stay on for checkout and check-in. |
| `BSH_BRIDGE_NATIVE_PORT` | the SSH listener port | |
| `LDAP_LOGIN_SUFFIX` | optional | Appended to the email local part (the script derives the directory login). |

Leave `BSH_BRIDGE_AUTH_PASSWORD` unset: passthrough and a Bridge password are mutually exclusive.

Connection used to verify the account and pin the host key:

| Variable | Value | Notes |
| --- | --- | --- |
| `BSH_TRANSPORT` | `ssh` | Without an SSH transport, set `BSH_TARGET_SSH_HOST_KEY` instead. |
| `BSH_TARGET_HOST` | `resource.<host attribute>` | The Linux server. |
| `BSH_TRANSPORT_USER` | `svc-britive-broker` | Administrative account the broker connects with. |
| `BSH_TRANSPORT_KEY_FILE` | path or secret reference | Never a literal. |
| `BSH_KNOWN_HOSTS` | path to `known_hosts` | Every host key type the server offers. |

## How the user connects

Native client: `ssh -p <native port> -l '<directory-login>%<target-host>' <bridge-host>`, then the
directory password. Browser: open the checkout link and type the directory password when asked.

## Tested with

Not exercised end to end. The method and variables follow the bsh reference
(<https://learn.britive.com/integrations/infrastructure/access-broker/bsh/methods/>); the same
passthrough pattern was run for Windows in `Windows/permissions/bsh-rdp-ad-group` (Bridge 4.0.0,
bsh 0.3.1). Run one checkout, sign-in and check-in before relying on it, and report what differs.
