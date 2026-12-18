# bsh-browser-capture-scope

Recorded access to a web application through Bridge's `browser` protocol. Britive creates no
account and changes nothing in the application: the user signs in with their own account, and
Bridge records what the tab loads.

On checkout, `bsh` registers a browser checkout whose capture lists name the **entry hosts**.
Bridge captures a tab that opens an entry host and then proxies and records everything that tab
loads. On check-in, `bsh` ends the checkout and the user cannot start new sessions under it.

Two connection paths exist, and a checkout permits one or both:

| Path | Permission variable | What it is |
| --- | --- | --- |
| The user's own browser | `BSH_NATIVE_ENABLED=true` | The Britive Bridge extension routes the tab through Bridge. |
| Bridge's hosted browser | `BSH_BROWSER_ENABLED=true` | Bridge runs Chromium and streams it. Needs the hosted browser enabled on the deployment. |

With both set to `false`, Bridge refuses the checkout ("requires a permitted access path").

The checkout script adds one field to `bsh`'s output, `start_url`, so a response template can show a
link: `BSH_START_URL` if set, else the first host in `BSH_CAPTURE_HOSTS`, else the first entry in
`BSH_CAPTURE_SUBDOMAINS`. A template that refers to `{{ start_url }}` fails if the field is missing,
so set at least one of those variables. The hosted path also outputs `bridge_url`, but only when
`BSH_BROWSER_ENABLED` is on; do not refer to `{{ bridge_url }}` in a template for an extension-only
permission.

Journeys: <https://learn.britive.com/integrations/business-apps/web-apps/>

## Permission variables

| Variable | Value | Notes |
| --- | --- | --- |
| `BSH_USER_EMAIL` | `user.email` | |
| `BSH_TRANSACTION_ID` | `profile.transactionId` | Required for checkout **and** check-in. |
| `BSH_SESSION_DURATION` | `profile.timeout` | |
| `BSH_LOG_LEVEL` | `error` | Britive keeps about 250 characters of a failed script's output; errors only. |
| `BSH_BRIDGE_RECORD_SESSION` | `true` | Record the session. |
| `BSH_CAPTURE_HOSTS` | for example `app.example.com` | Entry hosts, comma-separated. Bare names, no scheme, port or path. |
| `BSH_CAPTURE_SUBDOMAINS` | for example `apps.example.com` | Entry domains. Needs at least two labels. |
| `BSH_NATIVE_ENABLED` / `BSH_BROWSER_ENABLED` | `true` / `false` | Choose the extension path, the hosted path or both. |
| `BSH_START_URL` | optional | First page of a hosted session. Its host must be an entry host. The extension ignores it. |
| `BSH_BLOCKED_METHODS` | optional, for example `DELETE` | HTTP methods Bridge refuses. |
| `BSH_SANITIZE_HEADERS_EXTEND`, `BSH_SANITIZE_QUERY_PARAMS_EXTEND`, `BSH_SANITIZE_BODY_FIELDS_EXTEND` | optional | Add to the redaction lists; they cannot remove entries. |

`bsh` rejects `BSH_TARGET_BEARER_TOKEN` for this protocol, and the method selects Bridge mode
itself, so there is no `--mode` flag in the scripts.

## How the user connects

Extension: sign in to Bridge from the Britive Bridge extension and select the entry host under the
checkout. Hosted: open the checkout's `bridge_url`.

## Tested with

Bridge 4.0.0 (cluster mode, hosted browser pool and the extension listener enabled) and bsh 0.3.1:
checkout, both paths, recording, check-in. That run used the same `bsh` command with an explicit `--mode bridge`, and the same `start_url` helper; the
generic variable handling (`BSH_START_URL`, subdomain fallback, missing `jq`) was exercised only
against a stand-in `bsh` that prints JSON. Both browser paths are beta in Bridge 4.0.0.
Reference: <https://learn.britive.com/integrations/infrastructure/access-broker/bsh/methods/#browser-sessions>.
