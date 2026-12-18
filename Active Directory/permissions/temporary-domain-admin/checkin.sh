#!/bin/bash
#
# Britive permission: checkin
# Ends the Bridge checkout first (closes any live session), then deletes the temporary account
# that checkout.sh created. The account name is derived from the transaction id exactly as
# checkout.sh does.
#
# A failed deletion fails the check-in, so a privileged account left behind shows up as an
# error. The account also stops working at its directory expiry date.
# Inputs: TRANSACTION_ID, DC_HOST, WINRM_USER, WINRM_PASSWORD (or WINRM_PASSWORD_FILE),
# WINRM_SCHEME, WINRM_CA_CERT_PATH, AD_ACCOUNT_PREFIX (see checkout.sh).
set -euo pipefail

fail() { echo "ERROR: $*" >&2; exit 1; }
for v in TRANSACTION_ID DC_HOST WINRM_USER; do
  [ -n "${!v:-}" ] || fail "$v is not set"
done
if [ -z "${WINRM_PASSWORD:-}" ] && [ -n "${WINRM_PASSWORD_FILE:-}" ]; then
  WINRM_PASSWORD=$(cat "$WINRM_PASSWORD_FILE")
fi
[ -n "${WINRM_PASSWORD:-}" ] || fail "WINRM_PASSWORD is not set"
export WINRM_PASSWORD

PREFIX="${AD_ACCOUNT_PREFIX:-jit-}"
ACCOUNT="${PREFIX}$(printf '%s' "$TRANSACTION_ID" | sha256sum | cut -c1-$((20 - ${#PREFIX})))"

# 1. The Bridge checkout. A missing one is fine: it expired or was never registered.
if ! out=$(/opt/britive-broker/scripts/broker-bridge-api.sh checkout-delete "$TRANSACTION_ID" 2>&1); then
  case "$out" in
    *404*|*"not found"*|*"Not Found"*) echo "Bridge checkout $TRANSACTION_ID already gone" >&2 ;;
    *) fail "Bridge checkout delete failed: $(printf '%s' "$out" | head -c 180)" ;;
  esac
fi

# 2. The account.
ACCOUNT="$ACCOUNT" python3 - <<'PY'
import os, sys
import winrm

e = os.environ
sam = e["ACCOUNT"]
ps = r"""
$ErrorActionPreference = 'Stop'
Import-Module ActiveDirectory
$u = Get-ADUser -Filter "SamAccountName -eq '__SAM__'"
if ($u) { Remove-ADUser -Identity $u -Confirm:$false; "deleted __SAM__" } else { "absent __SAM__" }
""".replace("__SAM__", sam)
scheme = e.get("WINRM_SCHEME", "https")
port = 5985 if scheme == "http" else 5986
opts = {"ca_trust_path": e["WINRM_CA_CERT_PATH"]} if e.get("WINRM_CA_CERT_PATH") else {}
s = winrm.Session(f"{scheme}://{e['DC_HOST']}:{port}/wsman",
                  auth=(e["WINRM_USER"], e["WINRM_PASSWORD"]), transport="ntlm",
                  message_encryption="always" if scheme == "http" else "auto",
                  server_cert_validation="validate", operation_timeout_sec=40,
                  read_timeout_sec=50, **opts)
try:
    r = s.run_ps(ps)
except Exception as ex:
    sys.exit(f"ERROR: WinRM to {e['DC_HOST']} failed, {sam} NOT deleted: {type(ex).__name__}: {str(ex)[:120]}")
if r.status_code != 0:
    err = r.std_err.decode("utf-8", "replace")
    msg = next((l for l in err.replace("_x000D__x000A_", "\n").splitlines()
                if l.strip() and not l.startswith(("#< CLIXML", "<Objs", "</Objs"))), err)[:160]
    sys.exit(f"ERROR: delete of {sam} failed (privileged account left behind): {msg}")
print(r.std_out.decode("utf-8", "replace").strip(), file=sys.stderr)
PY
echo '{"status": "checked in"}'
