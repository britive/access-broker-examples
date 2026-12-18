#!/bin/sh
# Britive permission: checkout
# One-time SSH key for a Linux account, registered with Bridge (recorded). See README.md.
set -eu
exec bsh checkout ssh --method ephemeral-key --mode bridge
