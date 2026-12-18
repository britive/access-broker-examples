#!/bin/bash
#
# Britive permission: checkout
# MongoDB Atlas database role through Bridge (recorded; browser client or native
# mongosh). The user never sees an Atlas credential.
#
# Why not bsh: bsh's `mongodb temp-user` creates users with MongoDB's createUser
# command, which Atlas does not allow. Atlas database users are managed only
# through the Atlas Admin API, so this script provisions with the API and then
# registers the Bridge checkout itself (the step bsh would otherwise do).
#
# Checkout:
#   1. Atlas Admin API token (service account client credentials).
#   2. Make sure Bridge's outbound IP is on the project's IP access list (one
#      permanent entry; Bridge leaves through a stable address, for example a NAT gateway).
#   3. Create a throwaway database user for this checkout: generated name and
#      password, the profile's role on the resource's database, scoped to the
#      cluster, deleteAfterDate = checkout expiry (Atlas removes it even if
#      checkin never runs).
#   4. Find the replica set's current primary (Bridge's native MongoDB proxy
#      connects to one host).
#   5. Register a recorded Bridge `mongodb` checkout holding that credential.
# Checkin (checkin.sh): delete the Bridge checkout, then the Atlas user.
#
# Inputs (profile permission variables):
#   ATLAS_CLIENT_ID    resource.<client id attribute>
#   ATLAS_CLIENT_SECRET  Atlas service-account secret, mapped from the Britive vault
#                      (permission default); or ATLAS_SECRET_ID = Secrets Manager
#                      secret {client_id, client_secret} as a fallback
#   ATLAS_PROJECT_ID   resource.<project id attribute>
#   ATLAS_CLUSTER      resource.<cluster attribute>   (cluster name, any case)
#   DB_NAME            resource.<database attribute> (database the role applies to)
#   DB_ROLE            built-in role, e.g. readWrite, dbAdmin (per profile)
#   USER_EMAIL         user.email
#   TRANSACTION_ID     profile.transactionId
#   SESSION_SECONDS    profile.timeout      (seconds)
#   BRIDGE_URL         public Bridge URL, e.g. https://bridge.example.com
#   BRIDGE_AUTH_PASSWORD  user.bridge_password (optional; generated and returned
#                      when empty; native MongoDB always needs one)
#   BRIDGE_EGRESS_IP   optional; default: looked up via checkip.amazonaws.com
# Output: JSON for the response templates (bridge_url, native_command,
# native_username, bridge_password, expires_at, session_recording).
# Diagnostics go to stderr; Britive keeps ~250 chars of a failure, so the first
# line of an error says what failed.
set -euo pipefail

# Atlas service-account key. Preferred: the permission maps it from the Britive
# vault (a permission default), so it arrives as ATLAS_CLIENT_SECRET with
# ATLAS_CLIENT_ID = resource.<client id attribute>. Fallback: ATLAS_SECRET_ID names an AWS
# Secrets Manager secret {client_id, client_secret}, read with the Bridge task
# role. (Britive no longer lets the resource's own password attribute flow into
# a checkout variable: RM-0065.)
if [ -z "${ATLAS_CLIENT_SECRET:-}" ] && [ -n "${ATLAS_SECRET_ID:-}" ]; then
  SECRET_JSON=$(aws secretsmanager get-secret-value --secret-id "$ATLAS_SECRET_ID" \
    --region "${AWS_REGION:-us-east-1}" --query SecretString --output text 2>/dev/null) ||
    { echo "ERROR: cannot read Atlas key from Secrets Manager secret $ATLAS_SECRET_ID" >&2; exit 1; }
  ATLAS_CLIENT_ID=${ATLAS_CLIENT_ID:-$(printf '%s' "$SECRET_JSON" | jq -r '.client_id // empty')}
  ATLAS_CLIENT_SECRET=$(printf '%s' "$SECRET_JSON" | jq -r '.client_secret // empty')
  unset SECRET_JSON
fi

fail() { echo "ERROR: $*" >&2; exit 1; }
for v in ATLAS_CLIENT_ID ATLAS_CLIENT_SECRET ATLAS_PROJECT_ID ATLAS_CLUSTER DB_NAME DB_ROLE USER_EMAIL TRANSACTION_ID SESSION_SECONDS BRIDGE_URL; do
  [ -n "${!v:-}" ] || fail "$v is not set"
done
for c in curl jq openssl base64; do command -v "$c" >/dev/null || fail "$c not installed"; done

API=https://cloud.mongodb.com/api/atlas/v2
ACCEPT="Accept: application/vnd.atlas.2025-02-19+json"
TMP=$(mktemp); trap 'rm -f "$TMP"' EXIT

# Deterministic per checkout, so checkin can find it without state.
ATLAS_USER="bridge-$(printf '%s' "$TRANSACTION_ID" | tr -cd 'a-zA-Z0-9' | tr 'A-Z' 'a-z' | cut -c1-40)"
NOW=$(date -u +%s)
EXPIRES=$(( NOW + SESSION_SECONDS ))
DELETE_AFTER=$(date -u -d "@$EXPIRES" +%Y-%m-%dT%H:%M:%SZ)

# 1. token (client credentials in a Basic header, never on the command line)
TOKEN=$(printf '%s:%s' "$ATLAS_CLIENT_ID" "$ATLAS_CLIENT_SECRET" | base64 | tr -d '\n' |
  { read -r b; curl -sS -m 20 -X POST https://cloud.mongodb.com/api/oauth/token \
      -H "Authorization: Basic $b" -H "Content-Type: application/x-www-form-urlencoded" \
      -d grant_type=client_credentials; } | jq -r '.access_token // empty')
[ -n "$TOKEN" ] || fail "Atlas token request failed (check the service account on the resource)"

atlas() {  # atlas METHOD PATH [JSON] -> body in $TMP, prints HTTP code
  local m=$1 p=$2 d=${3:-}
  if [ -n "$d" ]; then
    curl -sS -m 30 -o "$TMP" -w '%{http_code}' -X "$m" "$API$p" -H "Authorization: Bearer $TOKEN" -H "$ACCEPT" \
      -H "Content-Type: application/json" -d "$d"
  else
    curl -sS -m 30 -o "$TMP" -w '%{http_code}' -X "$m" "$API$p" -H "Authorization: Bearer $TOKEN" -H "$ACCEPT"
  fi
}

# 2. Bridge's outbound IP on the access list (idempotent; never removed here,
#    because every Bridge checkout shares it).
EGRESS_IP=${BRIDGE_EGRESS_IP:-$(curl -sS -m 10 https://checkip.amazonaws.com | tr -d '[:space:]')}
[ -n "$EGRESS_IP" ] || fail "could not determine Bridge's outbound IP"
code=$(atlas GET "/groups/$ATLAS_PROJECT_ID/accessList/$EGRESS_IP")
if [ "$code" != 200 ]; then
  code=$(atlas POST "/groups/$ATLAS_PROJECT_ID/accessList" \
    "$(jq -n --arg ip "$EGRESS_IP" '[{ipAddress: $ip, comment: "Britive Bridge"}]')")
  # Not fatal: the service account may lack access-list rights while the IP is
  # already allowed by hand (Atlas > Network Access). Bridge fails to connect
  # at session start if it is not.
  case "$code" in 2*) echo "added $EGRESS_IP to the Atlas access list" >&2 ;;
    *) echo "WARN: could not add $EGRESS_IP to the Atlas access list (HTTP $code); allow it in Atlas Network Access" >&2 ;; esac
fi

# 3. throwaway database user, scoped to the cluster. Atlas matches scope names
#    exactly, and resources may hold the name in another case (for example
#    "mycluster" vs cluster "MyCluster"), so use the name Atlas reports.
code=$(atlas GET "/groups/$ATLAS_PROJECT_ID/clusters")
[ "$code" = 200 ] || fail "Atlas cluster lookup failed: HTTP $code"
CLUSTER_NAME=$(jq -r --arg cl "$ATLAS_CLUSTER" '[.results[] | select((.name | ascii_downcase) == ($cl | ascii_downcase))][0].name // empty' "$TMP")
[ -n "$CLUSTER_NAME" ] || fail "no cluster named $ATLAS_CLUSTER in project $ATLAS_PROJECT_ID"
PASSWORD=$(openssl rand -base64 36 | tr -dc 'A-Za-z0-9' | cut -c1-32)
body=$(jq -n --arg u "$ATLAS_USER" --arg p "$PASSWORD" --arg role "$DB_ROLE" --arg db "$DB_NAME" \
  --arg cl "$CLUSTER_NAME" --arg del "$DELETE_AFTER" --arg who "$USER_EMAIL" '{
    databaseName: "admin", username: $u, password: $p,
    roles: [{roleName: $role, databaseName: $db}],
    scopes: [{name: $cl, type: "CLUSTER"}],
    deleteAfterDate: $del,
    description: ("Britive Bridge checkout for " + $who)}')
code=$(atlas POST "/groups/$ATLAS_PROJECT_ID/databaseUsers" "$body")
case "$code" in 2*) ;; *) fail "Atlas user create failed: HTTP $code $(head -c 150 "$TMP")" ;; esac

rollback() { atlas DELETE "/groups/$ATLAS_PROJECT_ID/databaseUsers/admin/$ATLAS_USER" >/dev/null || true; }

# 4. current primary of the cluster's replica set (userAlias = the public name
#    that matches the cluster's TLS certificate)
code=$(atlas GET "/groups/$ATLAS_PROJECT_ID/processes")
[ "$code" = 200 ] || { rollback; fail "Atlas processes lookup failed: HTTP $code"; }
CL=$(printf '%s' "$ATLAS_CLUSTER" | tr 'A-Z' 'a-z')
PRIMARY=$(jq -r --arg cl "$CL" '[.results[] | select(.typeName == "REPLICA_PRIMARY")
  | select(((.userAlias // .hostname) | ascii_downcase | startswith($cl + "-")))][0]
  | "\(.userAlias // .hostname):\(.port)"' "$TMP")
case "$PRIMARY" in ""|null*|*:null) rollback; fail "no primary found for cluster $ATLAS_CLUSTER" ;; esac
TARGET_HOST=${PRIMARY%:*}; TARGET_PORT=${PRIMARY##*:}

# 5. Bridge checkout (private checkout API through the image's helper)
BRIDGE_PW=${BRIDGE_AUTH_PASSWORD:-}
GENERATED=false
if [ -z "$BRIDGE_PW" ]; then BRIDGE_PW=$(openssl rand -base64 24 | tr -dc 'A-Za-z0-9' | cut -c1-20); GENERATED=true; fi
payload=$(jq -n --arg tx "$TRANSACTION_ID" --arg who "$USER_EMAIL" --arg host "$TARGET_HOST" \
  --argjson port "$TARGET_PORT" --arg u "$ATLAS_USER" --arg p "$PASSWORD" --arg db "$DB_NAME" \
  --arg bpw "$BRIDGE_PW" --argjson exp "$EXPIRES" '{
    transaction_id: $tx, protocol: "mongodb", username: $who,
    target_host: $host, target_port: $port, target_username: $u, target_password: $p,
    target_tls: true, target_database: $db,
    browser_enabled: true, native_enabled: true,
    native_auth: "bridge_credentials", bridge_auth_password: $bpw,
    record_session: true, expires_at: $exp}')
if ! out=$(printf '%s' "$payload" | /opt/britive-broker/scripts/broker-bridge-api.sh checkout-create --stdin 2>&1); then
  rollback; fail "Bridge refused the checkout: $(printf '%s' "$out" | head -c 180)"
fi

BRIDGE_HOST=$(printf '%s' "$BRIDGE_URL" | sed -E 's#^https?://##; s#/.*$##')
NATIVE_USER="${USER_EMAIL}%${TARGET_HOST}"
ENC_USER=$(jq -rn --arg s "$NATIVE_USER" '$s|@uri')
jq -n --arg url "${BRIDGE_URL%/}/connect?transaction_id=$TRANSACTION_ID" \
  --arg cmd "mongosh \"mongodb://${ENC_USER}@${BRIDGE_HOST}:27017/${DB_NAME}?directConnection=true&tls=true&authMechanism=SCRAM-SHA-256\"" \
  --arg nu "$NATIVE_USER" --arg bpw "$([ "$GENERATED" = true ] && printf '%s' "$BRIDGE_PW" || printf '(your Bridge password)')" \
  --arg exp "$(date -u -d "@$EXPIRES" +%Y-%m-%dT%H:%M:%SZ)" --arg db "$DB_NAME" --arg role "$DB_ROLE" '{
    bridge_url: $url, native_command: $cmd, native_username: $nu, bridge_password: $bpw,
    expires_at: $exp, session_recording: "on", database: $db, role: $role}'
