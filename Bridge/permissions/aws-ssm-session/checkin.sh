#!/bin/sh
# Britive permission: checkin
# Ends the Bridge checkout. Nothing was created on the instance.
set -eu
exec bsh checkin aws-ssm --method session
