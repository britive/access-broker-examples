#!/bin/sh
# Britive permission: checkout
# Temporary login for a recorded session through Bridge. See README.md.
set -eu

# Administrative credentials arrive as secret references built from one resource attribute,
# so the password never passes through Britive or this script: bsh reads it at run time.
: "${DB_SECRET_ID:?DB_SECRET_ID is not set (map it to the admin secret attribute of the resource)}"
region="${DB_SECRET_REGION:-us-east-1}"
export BSH_TRANSPORT_USER="aws-sm://${DB_SECRET_ID}?key=username&region=${region}"
export BSH_TRANSPORT_PASSWORD="aws-sm://${DB_SECRET_ID}?key=password&region=${region}"

exec bsh checkout postgres --method temp-user --mode bridge
