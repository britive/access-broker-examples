#!/bin/sh
# Britive permission: checkout
# Recorded access through Bridge's explicit HTTP proxy, limited to the hosts in the capture scope.
# See README.md.
set -eu
exec bsh checkout http --method capture-scope --mode bridge
