# bsh-postgres-temp-user-bridge

A recorded PostgreSQL session through Bridge with a temporary login the user never sees.

On checkout, `bsh` connects as the administrative account, creates a login with a generated
password and the roles in `BSH_ROLES` in the permission variables, and registers a recorded Bridge checkout
that holds the login. The user connects from the browser SQL client, or with `psql` signed in to
Bridge. On check-in, `bsh` ends the Bridge checkout, then drops the login. The login has a `VALID UNTIL` equal to the session end, so the database stops accepting it even if check-in never runs.

Journey: <https://learn.britive.com/integrations/databases/postgresql/bridge-session/>

## Permission variables

| Variable | Value | Notes |
| --- | --- | --- |
| `BSH_USER_EMAIL` | `user.email` | The requesting user's Britive identity. |
| `BSH_TRANSACTION_ID` | `profile.transactionId` | Required for checkout **and** check-in. |
| `BSH_SESSION_DURATION` | `profile.timeout` | Session and login lifetime. |
| `BSH_LOG_LEVEL` | `error` | Britive keeps about 250 characters of a failed script's output; errors only. |
| `BSH_TARGET_HOST` / `BSH_TARGET_PORT` | resource attribute / `5432` | The database. |
| `BSH_TARGET_DATABASE` | the database the roles apply to | Grant scope and the database returned to the user. |
| `BSH_ROLES` | e.g. `pg_read_all_data` | Existing roles to grant. `BSH_GRANTS` takes named privileges, never `ALL PRIVILEGES`. |
| `DB_SECRET_ID` | `resource.<secret attribute>` | Secret holding `username` and `password` of the administrative account. |
| `DB_SECRET_REGION` | optional | Region of that secret. Default `us-east-1`. |
| `BSH_TARGET_TLS` | `true` | Bridge connects to the target over TLS. |
| `BSH_NATIVE_AUTH` | `bridge_credentials` | |
| `BSH_BRIDGE_AUTH_PASSWORD` | `user.bridge_password` | Generated and returned when the user has none. |
| `BSH_BRIDGE_RECORD_SESSION` | `true` | Record the session. |
| `BSH_BROWSER_ENABLED` / `BSH_NATIVE_ENABLED` | `true` | Offer the browser SQL client and the native client. |
| `BSH_BRIDGE_NATIVE_PORT` | `5432` | The listener on Bridge. |

The secret reference uses AWS Secrets Manager (`aws-sm://`). Other sources work the same way; see
the bsh value-references page. Never map a password to a plain variable.

Never set `BSH_TARGET_CA_CERT` to a CA bundle: Bridge uses it as the session's target CA and the
checkout fails with an invalid CA error. Set it only for one private CA that signed the database
certificate.

Bridge supports only `md5` or cleartext for the backend login, not `scram-sha-256`. On Amazon RDS
set `password_encryption` to `md5` in the parameter group before the logins are created.
PostgreSQL logins expire with `BSH_SESSION_DURATION`.

Use a **raw-text** response template for `native_command`: it can contain double quotes, which
break a JSON template.

## Other methods

`role-grant` (standing account) and `rotate-password` (vaulted account) take the same variables;
change `--method` in both scripts. `role-grant` needs an existing login and `BSH_ROLES`;
`rotate-password` needs `BSH_SHARED_ACCOUNT`.

## Tested with

Britive Bridge 3.0.2 (co-located broker) and bsh 0.2.0, in November 2026, against an Amazon RDS for PostgreSQL instance.
Checkout, browser session, check-in. The native client path is not recorded as run with this version [VERIFY].
The lab run exported the administrative user through a different variable name (`BSH_DB_USER`); this
folder uses the documented `BSH_TRANSPORT_USER` [VERIFY on your bsh version].
**Not re-run on Bridge 4.0.0 or bsh 0.3.1** [VERIFY]: run one checkout and check-in before relying on it.
Reference: <https://learn.britive.com/integrations/infrastructure/access-broker/bsh/>.
