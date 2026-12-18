#!/bin/sh
# Britive permission: checkout
# Break-glass: rotates a shared admin account's password for the checkout; only Bridge sees it. See README.md.
set -eu
exec bsh checkout rdp --method ad-rotate-password --mode bridge
