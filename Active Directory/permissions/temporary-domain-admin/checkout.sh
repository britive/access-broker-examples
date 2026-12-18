#!/bin/bash
#
# Britive permission: checkout
# Temporary privileged directory account with a recorded RDP session through Bridge.
#
# bsh has no method that creates a directory account, so this script creates it with the
# ActiveDirectory PowerShell module over WinRM and registers the Bridge checkout itself.
#
# Checkout:
#   1. On the domain controller (DC_HOST) create <prefix><hash of the transaction id> in
#      AD_USER_OU with a generated password, add it to AD_GROUPS, and set
#      AccountExpirationDate to the checkout end. The directory refuses new logons after that
#      time even if check-in never runs.
#   2. Register a recorded Bridge RDP checkout to TARGET_HOST that holds the credential.
#      The user never sees it. If Bridge refuses, the account is deleted again.
# Check-in (checkin.sh): delete the Bridge checkout, then the account.
#
# Inputs (permission variables):
#   USER_EMAIL            user.email
#   TRANSACTION_ID        profile.transactionId
#   SESSION_SECONDS       profile.timeout (seconds)
#   BRIDGE_URL            public Bridge URL, e.g. https://bridge.example.com
#   BRIDGE_AUTH_PASSWORD  user.bridge_password (optional; generated and returned when empty)
#   TARGET_HOST           RDP target; must match its RDP certificate name
#   DC_HOST               domain controller that runs the AD cmdlets (WinRM)
#   WINRM_USER            provisioning account, for example CORP\svc-britive-broker
#   WINRM_PASSWORD        its password (a password-type variable), or WINRM_PASSWORD_FILE
#   WINRM_SCHEME          https (default, 5986) or http (5985, NTLM message encryption)
#   WINRM_CA_CERT_PATH    optional CA PEM that signed the WinRM certificate
#   AD_DOMAIN             NetBIOS domain for the RDP logon, for example CORP
#   AD_USER_OU            OU for the temporary accounts
#   AD_GROUPS             groups to join, ';'-separated (default: Domain Admins)
#   AD_ACCOUNT_PREFIX     default jit-   (sAMAccountName is at most 20 characters)
# Output: JSON for the response templates (bridge_url, native_command, native_username,
# bridge_password, expires_at, session_recording, account). Diagnostics go to stderr; Britive
# keeps about 250 characters of a failure, so the first line of an error says what failed.
set -euo pipefail

fail() { echo "ERROR: $*" >&2; exit 1; }
for c in python3 jq openssl sha256sum; do command -v "$c" >/dev/null || fail "$c not installed"; done
for v in USER_EMAIL TRANSACTION_ID SESSION_SECONDS BRIDGE_URL TARGET_HOST DC_HOST WINRM_USER \
         AD_DOMAIN AD_USER_OU; do
  [ -n "${!v:-}" ] || fail "$v is not set"
done
case "$SESSION_SECONDS" in ''|*[!0-9]*) fail "SESSION_SECONDS is not a number: $SESSION_SECONDS" ;; esac
if [ -z "${WINRM_PASSWORD:-}" ] && [ -n "${WINRM_PASSWORD_FILE:-}" ]; then
  WINRM_PASSWORD=$(cat "$WINRM_PASSWORD_FILE")
fi
[ -n "${WINRM_PASSWORD:-}" ] || fail "WINRM_PASSWORD is not set"
export WINRM_PASSWORD

# Account name from the transaction id: check-in derives the same name.
PREFIX="${AD_ACCOUNT_PREFIX:-jit-}"
ACCOUNT="${PREFIX}$(printf '%s' "$TRANSACTION_ID" | sha256sum | cut -c1-$((20 - ${#PREFIX})))"
# 28 random characters plus one of each class (domain complexity rules).
PASSWORD="$(openssl rand -base64 48 | tr -dc 'A-Za-z0-9' | cut -c1-28)Aa9#"
EXPIRES=$(( $(date +%s) + SESSION_SECONDS ))
EXPIRES_ISO=$(date -u -d "@$EXPIRES" +%Y-%m-%dT%H:%M:%SZ)

# Run PowerShell on the DC. Arguments travel as base64 JSON inside the script, so there are no
# quoting problems and no secret in a command line.
run_ps() {  # $1 = action (create|delete)
  ACTION="$1" ACCOUNT="$ACCOUNT" PASSWORD="$PASSWORD" EXPIRES_ISO="$EXPIRES_ISO" python3 - <<'PY'
import base64, json, os, sys
import winrm

e = os.environ
args = {
    "action": e["ACTION"], "sam": e["ACCOUNT"], "password": e["PASSWORD"],
    "expires": e["EXPIRES_ISO"], "ou": e["AD_USER_OU"], "owner": e["USER_EMAIL"],
    "tx": e["TRANSACTION_ID"],
    "groups": [g.strip() for g in e.get("AD_GROUPS", "Domain Admins").split(";") if g.strip()],
}
blob = base64.b64encode(json.dumps(args).encode()).decode()
ps = r"""
$ErrorActionPreference = 'Stop'
Import-Module ActiveDirectory
$a = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('__BLOB__')) | ConvertFrom-Json
$u = Get-ADUser -Filter "SamAccountName -eq '$($a.sam)'"
if ($a.action -eq 'delete') {
  if ($u) { Remove-ADUser -Identity $u -Confirm:$false; "deleted $($a.sam)" } else { "absent $($a.sam)" }
  return
}
$pw  = ConvertTo-SecureString $a.password -AsPlainText -Force
$exp = ([DateTime]::Parse($a.expires, [Globalization.CultureInfo]::InvariantCulture,
        [Globalization.DateTimeStyles]::AdjustToUniversal)).ToLocalTime()
$desc = "Britive temporary account for $($a.owner), transaction $($a.tx); deleted at check-in"
if ($u) {   # retried checkout: same name, fresh password and expiry
  Set-ADAccountPassword -Identity $u -Reset -NewPassword $pw
  Set-ADUser -Identity $u -AccountExpirationDate $exp -Description $desc -Enabled $true
} else {
  $dns = (Get-ADDomain).DNSRoot
  New-ADUser -Name $a.sam -SamAccountName $a.sam -UserPrincipalName "$($a.sam)@$dns" `
    -DisplayName "Temporary admin ($($a.owner))" -Description $desc -Path $a.ou `
    -AccountPassword $pw -Enabled $true -AccountExpirationDate $exp `
    -ChangePasswordAtLogon $false -PasswordNeverExpires $false
}
foreach ($g in $a.groups) { Add-ADGroupMember -Identity $g -Members $a.sam }
"created $($a.sam) in $($a.groups -join ', ') until $exp"
""".replace("__BLOB__", blob)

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
except Exception as ex:  # connection or authentication problems
    sys.exit(f"ERROR: WinRM to {e['DC_HOST']} failed: {type(ex).__name__}: {str(ex)[:150]}")
out = r.std_out.decode("utf-8", "replace").strip()
if r.status_code != 0:
    err = r.std_err.decode("utf-8", "replace")
    # PowerShell CLIXML errors: keep the first readable message line
    msg = next((l for l in err.replace("_x000D__x000A_", "\n").splitlines()
                if l.strip() and not l.startswith(("#< CLIXML", "<Objs", "</Objs"))), err)[:180]
    sys.exit(f"ERROR: AD {e['ACTION']} of {e['ACCOUNT']} on {e['DC_HOST']} failed: {msg}")
print(out, file=sys.stderr)
PY
}

run_ps create || exit 1
rollback() { run_ps delete >/dev/null 2>&1 || echo "WARN: rollback could not delete $ACCOUNT" >&2; }

# Register the Bridge checkout through the broker helper.
BRIDGE_PW=${BRIDGE_AUTH_PASSWORD:-}
GENERATED=false
if [ -z "$BRIDGE_PW" ]; then
  BRIDGE_PW=$(openssl rand -base64 24 | tr -dc 'A-Za-z0-9' | cut -c1-20); GENERATED=true
fi
payload=$(jq -n --arg tx "$TRANSACTION_ID" --arg who "$USER_EMAIL" --arg host "$TARGET_HOST" \
  --arg u "$ACCOUNT" --arg p "$PASSWORD" --arg d "$AD_DOMAIN" --arg bpw "$BRIDGE_PW" \
  --argjson exp "$EXPIRES" '{
    transaction_id: $tx, protocol: "rdp", username: $who,
    target_host: $host, target_port: 3389, target_username: $u, target_password: $p,
    target_domain: $d, rdp_security: "nla", rdp_enable_drive: false,
    browser_enabled: true, native_enabled: true,
    native_auth: "bridge_credentials", bridge_auth_password: $bpw,
    record_session: true, expires_at: $exp}')
if ! out=$(printf '%s' "$payload" | /opt/britive-broker/scripts/broker-bridge-api.sh checkout-create --stdin 2>&1); then
  rollback; fail "Bridge refused the checkout: $(printf '%s' "$out" | head -c 180)"
fi

BRIDGE_HOST=$(printf '%s' "$BRIDGE_URL" | sed -E 's#^https?://##; s#/.*$##')
NATIVE_USER="${USER_EMAIL}%${TARGET_HOST}"
# native_command holds the bare command only: extra text breaks copy and paste in some shells.
jq -n --arg url "${BRIDGE_URL%/}/connect?transaction_id=$TRANSACTION_ID" \
  --arg cmd "xfreerdp /v:${BRIDGE_HOST}:3389 /u:'${NATIVE_USER}'" \
  --arg nu "$NATIVE_USER" \
  --arg bpw "$([ "$GENERATED" = true ] && printf '%s' "$BRIDGE_PW" || printf '(your Bridge password)')" \
  --arg exp "$EXPIRES_ISO" --arg acct "${AD_DOMAIN}\\${ACCOUNT}" '{
    bridge_url: $url, native_command: $cmd, native_username: $nu, bridge_password: $bpw,
    expires_at: $exp, session_recording: "on", account: $acct}'
