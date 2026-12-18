# temporary-domain-admin

A temporary privileged directory account with a recorded RDP session through Britive Bridge.

`bsh` has no method that creates a directory account, so these scripts create the account with
the ActiveDirectory PowerShell module over WinRM and register the Bridge checkout themselves
through the broker helper (`/opt/britive-broker/scripts/broker-bridge-api.sh`).

On checkout:

1. Create `<prefix><hash of the transaction id>` in `AD_USER_OU` on the domain controller, with a
   generated password, in the groups listed in `AD_GROUPS` (default `Domain Admins`).
2. Set the account's expiry (`AccountExpirationDate`) to the end of the checkout. The directory
   refuses new logons after that time even if check-in never runs.
3. Register a recorded Bridge RDP checkout to `TARGET_HOST` that holds the credential. The user
   never sees it and signs in to Bridge with their Bridge password.
4. If Bridge refuses the checkout, delete the account again.

On check-in the Bridge checkout is deleted first (any live session ends), then the account.
The account name derives from the transaction id, so check-in needs no state. A failed deletion
fails the check-in, so a leftover privileged account shows up as an error. Running check-in twice
is safe.

Journey: <https://learn.britive.com/integrations/compute/windows/temporary-domain-admin/>

## Requirements

- Bridge with a co-located broker (the helper and `python3` with `pywinrm` are in the Bridge image), `jq` and `openssl`.
- WinRM to the domain controller (HTTPS 5986 by default) and a provisioning account allowed to create users in `AD_USER_OU` and add members to the groups.
- The target's RDP certificate chains to a CA Bridge trusts and carries `TARGET_HOST` as its name (see `Windows/bootstrap/rdp-certificates`).

## Permission variables

| Variable | Value | Notes |
| --- | --- | --- |
| `USER_EMAIL` | `user.email` | |
| `TRANSACTION_ID` | `profile.transactionId` | Checkout and check-in. |
| `SESSION_SECONDS` | `profile.timeout` | Seconds. |
| `BRIDGE_URL` | `https://bridge.example.com` | Public Bridge URL. |
| `BRIDGE_AUTH_PASSWORD` | `user.bridge_password` | Optional; generated and returned when empty. |
| `TARGET_HOST` | `resource.<host attribute>` | RDP target (the controller itself, or a member server). |
| `DC_HOST` | `resource.<controller attribute>` | Where the AD cmdlets run. |
| `WINRM_USER` | `CORP\svc-britive-broker` | |
| `WINRM_PASSWORD` | a password-type variable | Or `WINRM_PASSWORD_FILE`. Never in git. |
| `WINRM_SCHEME` / `WINRM_CA_CERT_PATH` | `https` (default) / CA PEM path | `http` (5985) uses NTLM message encryption. |
| `AD_DOMAIN` | `CORP` | NetBIOS name for the RDP logon. |
| `AD_USER_OU` | `OU=Temp,DC=corp,DC=example,DC=com` | |
| `AD_GROUPS` | `Domain Admins` | `;`-separated. Use the smallest group that does the job. |
| `AD_ACCOUNT_PREFIX` | `jit-` | sAMAccountName is at most 20 characters. |

Output (for response templates): `bridge_url`, `native_command`, `native_username`,
`bridge_password`, `expires_at`, `session_recording`, `account`. `native_command` holds only the
command, because extra text breaks copy and paste in some shells.

## Tested with

Bridge 4.0.0 (cluster mode, co-located broker), Windows Server 2022 domain controller. The test
ran checkout, confirmed the Bridge checkout, ran check-in (account deleted), and ran check-in
again (no error) using plain-HTTP WinRM with NTLM message encryption. The HTTPS path
(`WINRM_CA_CERT_PATH`) was not exercised.
