#!/bin/bash
#
# Britive permission: checkout
# Skeleton for a custom Bridge checkout, for targets that bsh has no method for.
# See README.md. Replace target_create() with calls to your target's API or CLI.
#
# Checkout:
#   1. Derive the account name from the transaction id (check-in derives the same name).
#   2. Create the account on the target with a generated password. Where the target supports it,
#      set the account's own expiry to the checkout end: it then stops working even if check-in
#      never runs.
#   3. Register a recorded Bridge checkout that holds the credential. The user never sees it.
#      If Bridge refuses, the account is removed again.
#
# Inputs (permission variables):
#   USER_EMAIL            user.email
#   TRANSACTION_ID        profile.transactionId
#   SESSION_SECONDS       profile.timeout (seconds)
#   BRIDGE_URL            public Bridge URL, for example https://bridge.example.com
#   BRIDGE_PROTOCOL       protocol the user connects with, for example rdp or postgres
#   TARGET_HOST           host Bridge connects to
#   TARGET_PORT           optional; omit to use the protocol default
#   EXTRA_PAYLOAD_JSON    optional JSON object merged into the checkout payload, for fields the
#                         protocol requires (for example {"target_domain":"CORP"})
#   BRIDGE_AUTH_PASSWORD  user.bridge_password (optional; generated and returned when empty)
#   ACCOUNT_PREFIX        optional, default jit-
#   BROKER_BRIDGE_API     optional, default /opt/britive-broker/scripts/broker-bridge-api.sh
#   SKELETON_DRY_RUN      true runs without a target: the stubs only log. For testing the flow.
# Output: a small JSON object for the response templates. Diagnostics go to stderr. Britive keeps
# about 250 characters of a failure and drops a checkout whose output is very large, so the first
# line of an error says what failed and the output stays short.
set -euo pipefail

fail() { echo "ERROR: $*" >&2; exit 1; }
for c in jq openssl; do command -v "$c" >/dev/null || fail "$c not installed"; done
for v in USER_EMAIL TRANSACTION_ID SESSION_SECONDS BRIDGE_URL BRIDGE_PROTOCOL TARGET_HOST; do
  [ -n "${!v:-}" ] || fail "$v is not set"
done
case "$SESSION_SECONDS" in ''|*[!0-9]*) fail "SESSION_SECONDS is not a number: $SESSION_SECONDS" ;; esac

HELPER="${BROKER_BRIDGE_API:-/opt/britive-broker/scripts/broker-bridge-api.sh}"
DRY_RUN="${SKELETON_DRY_RUN:-false}"

sha256() { if command -v sha256sum >/dev/null; then sha256sum; else shasum -a 256; fi; }

# 1. The account name comes from the transaction id. Respect the target's length limits.
ACCOUNT="${ACCOUNT_PREFIX:-jit-}$(printf '%s' "$TRANSACTION_ID" | sha256 | cut -c1-12)"
EXPIRES=$(( $(date +%s) + SESSION_SECONDS ))
# 28 random characters plus one of each class, for targets with complexity rules.
PASSWORD="$(openssl rand -base64 48 | tr -dc 'A-Za-z0-9' | cut -c1-28)Aa9#"

# --- Replace these two functions with your target's API or CLI. ---------------------------
# Create $ACCOUNT with $PASSWORD, expiring at epoch $EXPIRES if the target supports it. Send the
# password in a request body or on standard input, never as a command-line argument.
target_create() {
  [ "$DRY_RUN" = true ] && { echo "dry run: would create $ACCOUNT, expiry $EXPIRES" >&2; return 0; }
  fail "target_create is not implemented: edit checkout.sh"
}
# Remove $ACCOUNT. Succeed when it is already absent.
target_delete() {
  [ "$DRY_RUN" = true ] && { echo "dry run: would delete $ACCOUNT" >&2; return 0; }
  return 1
}
# -------------------------------------------------------------------------------------------

target_create || exit 1
rollback() { target_delete || echo "WARN: rollback could not remove $ACCOUNT" >&2; }

# 3. Register the Bridge checkout through the broker helper.
BRIDGE_PW="${BRIDGE_AUTH_PASSWORD:-}"
GENERATED=false
if [ -z "$BRIDGE_PW" ]; then
  BRIDGE_PW="$(openssl rand -base64 24 | tr -dc 'A-Za-z0-9' | cut -c1-20)"; GENERATED=true
fi
EXTRA="${EXTRA_PAYLOAD_JSON:-}"
[ -n "$EXTRA" ] || EXTRA='{}'
payload=$(jq -n --arg tx "$TRANSACTION_ID" --arg who "$USER_EMAIL" --arg proto "$BRIDGE_PROTOCOL" \
  --arg host "$TARGET_HOST" --arg port "${TARGET_PORT:-}" --arg u "$ACCOUNT" --arg p "$PASSWORD" \
  --arg bpw "$BRIDGE_PW" --argjson exp "$EXPIRES" --argjson extra "$EXTRA" '{
    transaction_id: $tx, username: $who, protocol: $proto,
    target_host: $host, target_username: $u, target_password: $p,
    browser_enabled: true, native_enabled: true,
    native_auth: "bridge_credentials", bridge_auth_password: $bpw,
    record_session: true, expires_at: $exp}
    + (if $port == "" then {} else {target_port: ($port | tonumber)} end) + $extra')

if ! out=$(printf '%s' "$payload" | "$HELPER" checkout-create --stdin 2>&1); then
  rollback
  fail "Bridge refused the checkout: $(printf '%s' "$out" | head -c 180)"
fi

# The native command template must hold the bare command: put nothing else in these fields.
BRIDGE_HOST=$(printf '%s' "$BRIDGE_URL" | sed -E 's#^https?://##; s#/.*$##')
NATIVE_USER="${USER_EMAIL}%${TARGET_HOST}"
jq -n --arg url "${BRIDGE_URL%/}/connect?transaction_id=$TRANSACTION_ID" \
  --arg host "$BRIDGE_HOST" --arg nu "$NATIVE_USER" \
  --arg bpw "$([ "$GENERATED" = true ] && printf '%s' "$BRIDGE_PW" || printf '(your Bridge password)')" \
  --arg exp "$(date -u -r "$EXPIRES" +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || date -u -d "@$EXPIRES" +%Y-%m-%dT%H:%M:%SZ)" '{
    bridge_url: $url, bridge_host: $host, native_username: $nu, bridge_password: $bpw,
    expires_at: $exp, session_recording: "on"}'
