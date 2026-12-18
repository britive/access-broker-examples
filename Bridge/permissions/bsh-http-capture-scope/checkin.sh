#!/bin/sh
# Britive permission: checkin
# Ends the Bridge checkout. Open proxy connections close.
set -eu
exec bsh checkin http --method capture-scope --mode bridge
