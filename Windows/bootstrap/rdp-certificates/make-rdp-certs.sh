#!/usr/bin/env bash
# Private CA + per-host RDP listener certificates for Britive Bridge target verification.
#
# Bridge verifies the TARGET's RDP certificate: it must chain to a CA Bridge
# trusts (BRIDGE_EXTRA_CA_CERTS) and its CN or a DNS SAN
# must equal the checkout's target_host EXACTLY (an IP target needs the IP in
# the CN/DNS SAN; an IP-type SAN alone is not enough). Self-signed Windows RDP
# certificates therefore no longer work. This script makes a small private CA
# once and one certificate per target host; Install-RdpCertificate.ps1 installs them.
#
# Usage:
#   ./make-rdp-certs.sh <target_host> [<target_host> ...]
#     target_host = the exact value the checkout uses as the RDP target
#                   (for example app-server-01.corp.example.com)
#
# Env:
#   OUT_DIR      - output directory (default: ./out, git-ignored)
#   CA_DAYS      - CA validity (default: 3650)
#   CERT_DAYS    - host cert validity (default: 730)
#   CA_SUBJECT   - CA subject (default: /CN=Example Bridge RDP CA)
#
# Output (OUT_DIR):
#   ca.key, ca.pem                 - CA private key (KEEP PRIVATE) and certificate
#   <host>.key/.crt/.pfx           - per-host key, certificate, PKCS#12 bundle
#   pfx-password                   - password protecting every .pfx
#   ca.pem is the CA certificate to add to Bridge's trusted CAs (BRIDGE_EXTRA_CA_CERTS).
set -euo pipefail

[ $# -ge 1 ] || { echo "usage: $0 <target_host> [...]" >&2; exit 2; }
OUT_DIR="${OUT_DIR:-$(cd "$(dirname "$0")" && pwd)/out}"
CA_DAYS="${CA_DAYS:-3650}"
CERT_DAYS="${CERT_DAYS:-730}"
CA_SUBJECT="${CA_SUBJECT:-/CN=Example Bridge RDP CA}"
umask 077
mkdir -p "$OUT_DIR"

# --- CA (created once, reused) ---------------------------------------------
if [ ! -f "$OUT_DIR/ca.key" ]; then
  echo "==> creating CA in $OUT_DIR" >&2
  openssl genrsa -out "$OUT_DIR/ca.key" 4096 2>/dev/null
  openssl req -x509 -new -key "$OUT_DIR/ca.key" -sha256 -days "$CA_DAYS" \
    -subj "$CA_SUBJECT" \
    -addext "basicConstraints=critical,CA:TRUE,pathlen:0" \
    -addext "keyUsage=critical,keyCertSign,cRLSign" \
    -out "$OUT_DIR/ca.pem"
else
  echo "==> reusing CA $OUT_DIR/ca.pem" >&2
fi
openssl x509 -in "$OUT_DIR/ca.pem" -noout -subject -enddate >&2

# One password for all PFX files
if [ ! -f "$OUT_DIR/pfx-password" ]; then
  openssl rand -base64 24 | tr -d '/+=' | head -c 24 > "$OUT_DIR/pfx-password"
fi
PFX_PASS="$(cat "$OUT_DIR/pfx-password")"

# --- per host ----------------------------------------------------------------
for host in "$@"; do
  echo "==> $host" >&2
  if [[ "$host" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    # IP target: CN + DNS SAN carry the literal IP (what RDP name matching
    # reads) and an IP SAN for strict clients.
    san="DNS:${host},IP:${host}"
  else
    san="DNS:${host}"
  fi
  ext="$(mktemp)"
  cat > "$ext" <<EOF
basicConstraints=CA:FALSE
keyUsage=critical,digitalSignature,keyEncipherment
extendedKeyUsage=serverAuth
subjectAltName=${san}
subjectKeyIdentifier=hash
authorityKeyIdentifier=keyid,issuer
EOF
  # RSA 2048 on purpose: the Windows RDP listener (Schannel) is only reliably
  # happy with RSA certificates.
  openssl genrsa -out "$OUT_DIR/$host.key" 2048 2>/dev/null
  openssl req -new -key "$OUT_DIR/$host.key" -subj "/CN=${host}" -out "$OUT_DIR/$host.csr"
  openssl x509 -req -in "$OUT_DIR/$host.csr" -CA "$OUT_DIR/ca.pem" -CAkey "$OUT_DIR/ca.key" \
    -CAcreateserial -days "$CERT_DAYS" -sha256 -extfile "$ext" -out "$OUT_DIR/$host.crt" 2>/dev/null
  rm -f "$ext" "$OUT_DIR/$host.csr"
  # PKCS#12 for Import-PfxCertificate. -legacy keeps RC2/3DES so Windows
  # Server 2022 imports it without the newer AES-256 PBES2 defaults; drop the
  # flag if your openssl has no -legacy provider.
  if ! openssl pkcs12 -export -legacy -inkey "$OUT_DIR/$host.key" -in "$OUT_DIR/$host.crt" \
        -certfile "$OUT_DIR/ca.pem" -name "Bridge RDP $host" -passout "pass:${PFX_PASS}" \
        -out "$OUT_DIR/$host.pfx" 2>/dev/null; then
    openssl pkcs12 -export -inkey "$OUT_DIR/$host.key" -in "$OUT_DIR/$host.crt" \
        -certfile "$OUT_DIR/ca.pem" -name "Bridge RDP $host" -passout "pass:${PFX_PASS}" \
        -out "$OUT_DIR/$host.pfx"
  fi
  openssl x509 -in "$OUT_DIR/$host.crt" -noout -subject -ext subjectAltName -enddate | sed 's/^/    /' >&2
  openssl verify -CAfile "$OUT_DIR/ca.pem" "$OUT_DIR/$host.crt" >&2
done

echo >&2
echo "CA certificate for Bridge (BRIDGE_EXTRA_CA_CERTS): $OUT_DIR/ca.pem" >&2
echo "Next: copy <host>.pfx and ca.pem to the host, then run Install-RdpCertificate.ps1 there." >&2
