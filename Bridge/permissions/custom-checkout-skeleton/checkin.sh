#!/bin/bash
#
# Britive permission: checkin
# Ends the Bridge checkout first (closes any live session), then removes the account that
# checkout.sh created. The account name is derived from the transaction id exactly as
# checkout.sh does. Safe to run twice.
#
# A failed removal fails the check-in, so an account left behind shows up as an error. Where the
# target supports an account expiry, checkout.sh set it to the checkout end as the backstop.
# Inputs: TRANSACTION_ID, ACCOUNT_PREFIX, BROKER_BRIDGE_API, SKELETON_DRY_RUN (see checkout.sh).
set -euo pipefail

fail() { echo "ERROR: $*" >&2; exit 1; }
[ -n "${TRANSACTION_ID:-}" ] || fail "TRANSACTION_ID is not set"

HELPER="${BROKER_BRIDGE_API:-/opt/britive-broker/scripts/broker-bridge-api.sh}"
DRY_RUN="${SKELETON_DRY_RUN:-false}"

sha256() { if command -v sha256sum >/dev/null; then sha256sum; else shasum -a 256; fi; }
ACCOUNT="${ACCOUNT_PREFIX:-jit-}$(printf '%s' "$TRANSACTION_ID" | sha256 | cut -c1-12)"

# --- Replace with your target's API or CLI. Succeed when the account is already absent. -------
target_delete() {
  [ "$DRY_RUN" = true ] && { echo "dry run: would delete $ACCOUNT" >&2; return 0; }
  fail "target_delete is not implemented: edit checkin.sh"
}
# ----------------------------------------------------------------------------------------------

# 1. The Bridge checkout. A missing one is fine: it expired or was never registered.
if ! out=$("$HELPER" checkout-delete "$TRANSACTION_ID" 2>&1); then
  case "$out" in
    *404*|*"not found"*|*"Not Found"*) echo "Bridge checkout $TRANSACTION_ID already gone" >&2 ;;
    *) fail "Bridge checkout delete failed: $(printf '%s' "$out" | head -c 180)" ;;
  esac
fi

# 2. The account. Do this even when step 1 found nothing.
target_delete || fail "account $ACCOUNT was NOT removed"
echo '{"status": "checked in"}'
