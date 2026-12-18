# custom-checkout-skeleton

A checkout and check-in pair for a target that `bsh` has no method for. It provisions a temporary
account with the target's own API, registers a recorded Bridge checkout that holds the credential,
and removes both at check-in. The user never sees the target credential.

Copy the folder and fill in the two stub functions, `target_create` and `target_delete`. Everything
else is the part every custom pair needs, so you do not have to rebuild it.

Journey: <https://learn.britive.com/integrations/infrastructure/access-broker/custom-bridge-checkouts/>

Worked examples that follow this shape: `Active Directory/permissions/temporary-domain-admin`
(privileged directory account over WinRM).

## What the scripts do

| Step | Checkout | Check-in |
| --- | --- | --- |
| Account name | prefix plus a hash of the transaction id | the same derivation, so no stored state |
| Target | `target_create`: account with the checkout end as its own expiry, where the target supports it | `target_delete`, after the Bridge checkout is gone |
| Bridge | `checkout-create --stdin` through the broker helper | `checkout-delete` first; an already-gone checkout is not an error |
| Failure | Bridge refuses: the account is removed again | A failed removal fails the check-in |
| Output | a few lines of JSON; diagnostics on stderr | `{"status": "checked in"}` |

## Permission variables

| Variable | Value | Notes |
| --- | --- | --- |
| `USER_EMAIL` | `user.email` | The requesting user's Britive identity. |
| `TRANSACTION_ID` | `profile.transactionId` | Required for checkout **and** check-in. |
| `SESSION_SECONDS` | `profile.timeout` | Seconds. Becomes `expires_at` and the account expiry. |
| `BRIDGE_URL` | `https://bridge.example.com` | Public Bridge URL, for the session link. |
| `BRIDGE_PROTOCOL` | `rdp`, `postgres`, ... | The protocol the user connects with. |
| `TARGET_HOST` | the resource's host attribute | The host Bridge connects to. |
| `TARGET_PORT` | optional | Omit to use the protocol default. |
| `EXTRA_PAYLOAD_JSON` | optional JSON object | Merged into the payload for fields the protocol needs, for example `{"target_domain":"CORP"}`. See the checkout payload reference. |
| `BRIDGE_AUTH_PASSWORD` | `user.bridge_password` | Optional; generated and returned when empty. |
| `ACCOUNT_PREFIX` | optional, default `jit-` | Respect the target's name length limits. |

Add whatever credentials your `target_create` needs as secret references or a Britive Vault link,
never as literals or arguments.

## Requirements

`bash`, `jq`, `openssl`, `sha256sum` (or `shasum`), and the broker helper
`/opt/britive-broker/scripts/broker-bridge-api.sh` (set `BROKER_BRIDGE_API` to use another path).
Check-in needs permission to delete Bridge checkouts: the co-located broker has it, an external
broker needs a checkout token that allows it.

## Try the flow without a target

`SKELETON_DRY_RUN=true` makes both stubs only log. With a real helper this registers and deletes a
real Bridge checkout against a nonexistent account, so use it on a test Bridge.

## Tested with

The control flow was run against a stand-in helper script, not a live Bridge, in dry-run mode:
checkout, Bridge refusing the checkout (account removed again), check-in, check-in when the
checkout is already gone, a missing variable, and the stubs failing loudly when not in dry run.
The payload was inspected for the expected fields. `bash -n` passes on both scripts. The target
stubs are placeholders. The same flow, with a real target, ran end to end in
`Active Directory/permissions/temporary-domain-admin` against Bridge 4.0.0.
