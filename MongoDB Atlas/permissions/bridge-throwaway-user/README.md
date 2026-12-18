# bridge-throwaway-user

A recorded MongoDB Atlas session through Bridge with a throwaway Atlas database user the person
never sees. This is a **custom script**: `bsh` has no method for it, because `bsh mongodb temp-user`
creates users with MongoDB's `createUser` command and Atlas refuses that command. Atlas database
users exist only through the Atlas Administration API.

Checkout:

1. Get an Atlas API token with the service account's client credentials.
2. Make sure Bridge's outbound address is on the project's IP access list (one permanent entry;
   every checkout shares it). Failure to add it is a warning, not an error.
3. Create a database user for this checkout: generated name (`bridge-<transaction id>`) and
   password, the profile's role on the database, scoped to the cluster, `deleteAfterDate` equal to
   the checkout end, so Atlas removes it even if check-in never runs. Atlas matches the scope name
   exactly and case-sensitively, so the script uses the cluster name Atlas reports.
4. Find the replica set's current primary through the processes API.
5. Register a recorded Bridge `mongodb` checkout that holds the credential, with
   `/opt/britive-broker/scripts/broker-bridge-api.sh checkout-create --stdin`. If Bridge refuses,
   the Atlas user is deleted again.

Check-in: delete the Bridge checkout first (this ends any live session), then the Atlas user. A
missing Bridge checkout is fine; a failed user delete fails the check-in, and Atlas still removes
the user at `deleteAfterDate`.

Journey: <https://learn.britive.com/integrations/databases/mongodb-atlas/bridge-access/>
Pattern: <https://learn.britive.com/integrations/infrastructure/access-broker/custom-bridge-checkouts/>

## Permission variables

| Variable | Value | Notes |
| --- | --- | --- |
| `ATLAS_CLIENT_ID` | `resource.<client id attribute>` | Atlas service account client ID. |
| `ATLAS_CLIENT_SECRET` | a vault reference | The client secret. Never a literal. Alternatively set `ATLAS_SECRET_ID` to an AWS Secrets Manager secret `{client_id, client_secret}`. |
| `ATLAS_PROJECT_ID` | `resource.<project id attribute>` | |
| `ATLAS_CLUSTER` | `resource.<cluster attribute>` | Cluster name, any case. |
| `DB_NAME` | `resource.<database attribute>` | Database the role applies to. |
| `DB_ROLE` | per profile | Built-in role such as `readWrite`, `dbAdmin`. |
| `USER_EMAIL` | `user.email` | |
| `TRANSACTION_ID` | `profile.transactionId` | Checkout and check-in. |
| `SESSION_SECONDS` | `profile.timeout` | In seconds. |
| `BRIDGE_URL` | Bridge's public URL | |
| `BRIDGE_AUTH_PASSWORD` | `user.bridge_password` | Optional; generated and returned when empty. |
| `BRIDGE_EGRESS_IP` | optional | Default: looked up through `checkip.amazonaws.com`. |
| `AWS_REGION` | optional | Region for `ATLAS_SECRET_ID`. Default `us-east-1`. |

Requirements on the broker: `curl`, `jq`, `openssl`, `base64`, GNU `date`, and the broker helper
at `/opt/britive-broker/scripts/broker-bridge-api.sh` (a co-located broker; an external broker
needs its Bridge broker token configured for the helper).

## What users get

A browser link and, for native clients, a Bridge login and password. The browser client takes JSON
database commands (`{"find": "orders", "filter": {}}`) and `show collections`, and has no
sessions or transactions. Native drivers (`mongosh`, Compass, `pymongo`) failed through Bridge
4.0.0: Bridge closes the drivers' unauthenticated monitoring connection [VERIFY on your Bridge
release]. Bridge's native MongoDB listener always serves TLS, so behind a load balancer use a TLS
listener and a TLS target group.

## Tested with

Britive Bridge 4.0.0 (cluster mode) and a MongoDB Atlas cluster: the checkout and check-in flow
was run end to end in a lab before this version was generalized. **This generalized version has not
been run against a real Atlas project.** It was run against stand-ins for `curl`, `date` and the
broker helper (user create, scope and expiry fields, primary lookup, Bridge payload, rollback when
Bridge refuses, check-in order). Run one checkout and check-in against a test project before you
rely on it.
