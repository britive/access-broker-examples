#!/bin/sh
# Britive permission: checkin
# Ends the Bridge checkout, then removes the keys bsh installed and any sudo grant.
set -eu
exec bsh checkin ssh --method ephemeral-key --mode bridge
