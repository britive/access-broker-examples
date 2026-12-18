#!/bin/sh
# Britive permission: checkin
# Ends the Bridge checkout, then rotates the password again.
set -eu
exec bsh checkin rdp --method ad-rotate-password --mode bridge
