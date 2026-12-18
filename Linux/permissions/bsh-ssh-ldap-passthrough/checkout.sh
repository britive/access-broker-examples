#!/bin/sh
# Britive permission: checkout
# Recorded SSH through Bridge; Bridge forwards the user's directory password. Nothing is
# provisioned on the target. See README.md.
set -eu

# The user's directory login: the email local part, plus LDAP_LOGIN_SUFFIX if set.
# With LDAP passthrough the Bridge login must equal what the user types at the native client.
ldap_login="${BSH_USER_EMAIL%@*}${LDAP_LOGIN_SUFFIX:-}"
export BSH_USERNAME="$ldap_login"
export BSH_BRIDGE_USERNAME="$ldap_login"

exec bsh checkout ssh --method ldap-passthrough --mode bridge
