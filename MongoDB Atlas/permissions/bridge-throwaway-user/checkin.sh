#!/bin/bash
#
# Britive permission: checkin
# Ends the Bridge checkout first (Bridge closes any live session), then deletes
# the throwaway Atlas database user this checkout created. The user name is
# derived from the transaction id exactly as in checkout.sh. If deletion fails,
# Atlas still removes the user at its deleteAfterDate (the checkout expiry);
# the failure is reported so it can be cleaned up sooner.
#
# Inputs: ATLAS_CLIENT_ID + ATLAS_CLIENT_SECRET (vault) or ATLAS_SECRET_ID,
# ATLAS_PROJECT_ID, TRANSACTION_ID
# (the other checkout variables are accepted and ignored).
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
for v in ATLAS_CLIENT_ID ATLAS_CLIENT_SECRET ATLAS_PROJECT_ID TRANSACTION_ID; do
  [ -n "${!v:-}" ] || fail "$v is not set"
done

ATLAS_USER="bridge-$(printf '%s' "$TRANSACTION_ID" | tr -cd 'a-zA-Z0-9' | tr 'A-Z' 'a-z' | cut -c1-40)"

# 1. Bridge checkout (a missing checkout is fine: already expired or deleted)
if ! out=$(/opt/britive-broker/scripts/broker-bridge-api.sh checkout-delete "$TRANSACTION_ID" 2>&1); then
  case "$out" in *404*|*"not found"*) echo "Bridge checkout already gone" >&2 ;;
    *) echo "WARN: Bridge checkout delete: $(printf '%s' "$out" | head -c 150)" >&2 ;; esac
fi

# 2. Atlas user
TOKEN=$(printf '%s:%s' "$ATLAS_CLIENT_ID" "$ATLAS_CLIENT_SECRET" | base64 | tr -d '\n' |
  { read -r b; curl -sS -m 20 -X POST https://cloud.mongodb.com/api/oauth/token \
      -H "Authorization: Basic $b" -H "Content-Type: application/x-www-form-urlencoded" \
      -d grant_type=client_credentials; } | jq -r '.access_token // empty')
[ -n "$TOKEN" ] || fail "Atlas token request failed; user $ATLAS_USER expires on its own at checkout end"
code=$(curl -sS -m 30 -o /dev/null -w '%{http_code}' -X DELETE \
  "https://cloud.mongodb.com/api/atlas/v2/groups/$ATLAS_PROJECT_ID/databaseUsers/admin/$ATLAS_USER" \
  -H "Authorization: Bearer $TOKEN" -H "Accept: application/vnd.atlas.2025-02-19+json")
case "$code" in
  2*|404) echo "removed $ATLAS_USER" >&2 ;;
  *) fail "Atlas user $ATLAS_USER delete failed: HTTP $code (Atlas deletes it at checkout end)" ;;
esac
