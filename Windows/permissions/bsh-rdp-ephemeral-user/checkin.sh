#!/bin/sh
# Britive permission: checkin
# Ends the Bridge checkout, then disables the account (BSH_DELETE_USER=true deletes it).
set -eu
exec bsh checkin rdp --method ephemeral-user --mode bridge
