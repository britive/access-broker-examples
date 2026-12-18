# bsh-http-capture-scope

Recorded access for scripts, command-line tools and applications that take a proxy setting. The
client sends its requests through Bridge's HTTP proxy; Bridge forwards only those to the hosts in
the checkout's capture scope, records each request in HAR format, and masks known secrets. Britive
creates no account and holds no target credential.

On checkout, `bsh` registers an HTTP checkout. On check-in, `bsh` ends it: open proxy connections
close and no new request is accepted under that grant.

`bsh` prints no proxy address (its `target` is empty and the output carries only `instructions`).
Put the address in a response template as static text, for example
`https://<email>:<bridge password>@bridge.example.com:8443`.

Journey: <https://learn.britive.com/integrations/business-apps/web-apps/record-api-and-web-access/>

## Permission variables

| Variable | Value | Notes |
| --- | --- | --- |
| `BSH_USER_EMAIL` | `user.email` | |
| `BSH_TRANSACTION_ID` | `profile.transactionId` | Required for checkout **and** check-in. |
| `BSH_SESSION_DURATION` | `profile.timeout` | |
| `BSH_LOG_LEVEL` | `error` | Britive keeps about 250 characters of a failed script's output; errors only. |
| `BSH_BRIDGE_RECORD_SESSION` | `true` | Record the traffic. |
| `BSH_CAPTURE_HOSTS` | for example `api.example.com` | Hosts the client may reach, comma-separated. Bare names. |
| `BSH_CAPTURE_SUBDOMAINS` | optional | Domains whose subdomains the client may reach. |
| `BSH_BLOCKED_METHODS` | optional, for example `DELETE,PUT` | Methods Bridge refuses. |
| `BSH_SANITIZE_HEADERS_EXTEND`, `BSH_SANITIZE_QUERY_PARAMS_EXTEND`, `BSH_SANITIZE_BODY_FIELDS_EXTEND` | optional | Add to the redaction lists. |
| `BSH_NATIVE_AUTH` | `bridge_credentials` | |
| `BSH_BRIDGE_AUTH_PASSWORD` | `user.bridge_password` | The proxy password. Generated and returned when the user has none. |
| `BSH_BRIDGE_NATIVE_PORT` | the proxy port, default `8443` | |
| `BSH_BROWSER_ENABLED` | `false` | The `http` protocol has no browser session. |

The client must trust the Bridge proxy CA to have HTTPS recorded.

## Known limit

`bsh` 0.3.1 cannot inject a target bearer token for `http` checkouts: it omits the host and port
that Bridge requires. Use the checkout API for that case.

## Tested with

Bridge 3.0.2 (bsh 0.2.0), then Bridge 4.0.0 (bsh 0.3.1) for the browser paths: an in-scope request
returned 200, a blocked method returned 403, and a request to another host was refused. The scripts
here are the two-line form of the permission that ran; they were not re-run in this exact folder.
Reference: <https://learn.britive.com/integrations/infrastructure/access-broker/bsh/methods/#http-capture-browser-sessions-and-bridge-role-sessions>.
