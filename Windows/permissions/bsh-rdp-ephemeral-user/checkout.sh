#!/bin/sh
# Britive permission: checkout
# Temporary local Windows account for RDP through Bridge (recorded). See README.md.
set -eu
exec bsh checkout rdp --method ephemeral-user --mode bridge
