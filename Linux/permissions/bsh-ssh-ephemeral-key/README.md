# bsh-ssh-ephemeral-key

A recorded SSH session to a Linux server through Bridge, with a one-time key the user never sees.

On checkout, `bsh` creates the target account if it does not exist, installs a freshly generated
public key, and registers a recorded Bridge checkout that holds the private key. The user connects
from the browser or with `ssh` signed in to Bridge. On check-in, `bsh` ends the Bridge checkout,
then removes the keys it installed and any `sudo` grant. The account stays unless
`BSH_DELETE_USER=true`.

To use an account that must already exist and must never be created by `bsh`, change both scripts to
`--method existing-user-key`. Both methods remove only keys that `bsh` installed, matched by the
user's email, so overlapping checkouts for one person are cleaned together.

Journey: <https://learn.britive.com/integrations/compute/linux/ssh-via-bridge/>
Elevated variant (`BSH_SUDO=true`): <https://learn.britive.com/integrations/compute/linux/elevated-ssh-sessions/>

## Permission variables

| Variable | Value | Notes |
| --- | --- | --- |
| `BSH_USER_EMAIL` | `user.email` | The requesting user's Britive identity. |
| `BSH_TRANSACTION_ID` | `profile.transactionId` | Required for checkout **and** check-in. |
| `BSH_SESSION_DURATION` | `profile.timeout` | Session length. |
| `BSH_LOG_LEVEL` | `error` | Britive keeps about 250 characters of a failed script's output; errors only. |
| `BSH_BRIDGE_RECORD_SESSION` | `true` | Record the session. |
| `BSH_BROWSER_ENABLED` / `BSH_NATIVE_ENABLED` | `true` | Offer the browser terminal and native `ssh`. |
| `BSH_NATIVE_AUTH` | `bridge_credentials` | |
| `BSH_BRIDGE_AUTH_PASSWORD` | `user.bridge_password` | Generated and returned when the user has none. |
| `BSH_BRIDGE_USER_PUBLIC_KEY` | `user.bridge_ssh_key` | Optional: key login to Bridge. |
| `BSH_BRIDGE_NATIVE_PORT` | the SSH listener port | |
| `BSH_SUDO` | `false` or `true` | `true` grants passwordless `sudo` for the checkout. |
| `BSH_USERNAME` | optional | Target account. Default: the email local part, lower case, letters and digits only, 32 characters at most. |

Provisioning connection:

| Variable | Value | Notes |
| --- | --- | --- |
| `BSH_TRANSPORT` | `ssh` | How the broker reaches the target. |
| `BSH_TARGET_HOST` | `resource.<host attribute>` | The Linux server. |
| `BSH_TRANSPORT_USER` | `svc-britive-broker` | Administrative account the broker provisions with. |
| `BSH_TRANSPORT_KEY_FILE` | path or secret reference | The broker's private key. Never a literal. |
| `BSH_KNOWN_HOSTS` | path to `known_hosts` | Must hold **every** host key type the server offers. |
| `BSH_TRANSPORT_SUDO` | `true` | When the administrative account is not root. |

`bsh` pins the target's SSH host key for Bridge from its own verified connection; there is no host
key setting to add.

## How the user connects

Native client: `ssh -p <native port> -l '<email>%<target-host>' <bridge-host>`, with the Bridge
password (or key). Browser: open the checkout link.

## Migrating from hand-written scripts

Audit `~/.ssh/authorized_keys` on the targets first. Keys that older scripts left behind are not
recognized by `bsh` and are never removed.

## Tested with

Britive Bridge 4.0.0 (cluster mode, co-located broker) and bsh 0.3.1, against Linux servers:
checkout, browser and native sessions, check-in, with and without `BSH_SUDO`.
Reference: <https://learn.britive.com/integrations/infrastructure/access-broker/bsh/>.
