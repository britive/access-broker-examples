#!/bin/sh
# Britive permission: checkin
# Ends the Bridge checkout, then disables the admin account again.
set -eu

# The user's AD login: the email local part, plus AD_LOGIN_SUFFIX if set.
# With LDAP passthrough the Bridge login must equal what the user types at the native client.
ad_login="${BSH_USER_EMAIL%@*}${AD_LOGIN_SUFFIX:-}"
export BSH_USERNAME="$ad_login"
export BSH_AD_USER_ATTR="${BSH_AD_USER_ATTR:-sAMAccountName}"
if [ "${BSH_NATIVE_AUTH:-}" = "ldap" ]; then
  export BSH_BRIDGE_USERNAME="$ad_login"
fi

exec bsh checkin rdp --method ad-enable-account --mode bridge
