#!/bin/sh
# Britive permission: checkin
# Ends the Bridge checkout. Nothing in the web application changes.
set -eu
exec bsh checkin browser --method capture-scope
