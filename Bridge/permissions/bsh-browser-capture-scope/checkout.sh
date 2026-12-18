#!/bin/sh
# Britive permission: checkout
# Recorded web access through Bridge's browser protocol. Nothing is created in the web
# application: the user signs in to it themselves. See README.md.
set -eu

# bsh's browser output has no session link (its "target" is empty) and, on the extension path,
# no start page. Add start_url so a response template can offer "open the site":
# BSH_START_URL if set, else the first capture host, else the first capture subdomain.
out=$(bsh checkout browser --method capture-scope) || exit $?

first_of() { printf '%s' "$1" | cut -d, -f1 | tr -d ' '; }
if [ -n "${BSH_START_URL:-}" ]; then
  start="$BSH_START_URL"
elif [ -n "${BSH_CAPTURE_HOSTS:-}" ]; then
  start="https://$(first_of "$BSH_CAPTURE_HOSTS")/"
elif [ -n "${BSH_CAPTURE_SUBDOMAINS:-}" ]; then
  start="https://$(first_of "$BSH_CAPTURE_SUBDOMAINS")/"
else
  start=""
fi

if [ -n "$start" ] && command -v jq >/dev/null 2>&1; then
  printf '%s' "$out" | jq -c --arg u "$start" '. + {start_url: $u}'
else
  printf '%s\n' "$out"
fi
