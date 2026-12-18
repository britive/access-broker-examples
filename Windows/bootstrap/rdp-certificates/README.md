# rdp-certificates

Certificates for the Remote Desktop listener on Windows targets that Britive Bridge connects to.

Bridge verifies the target's RDP certificate before it forwards credentials. The certificate must
chain to a CA that Bridge trusts and must carry the checkout's RDP target as its CN or DNS SAN.
The self-signed certificate Windows generates fails both tests.

| File | Purpose |
| --- | --- |
| `make-rdp-certs.sh` | Creates a private CA once, then one RSA-2048 certificate and PKCS#12 bundle per target host. |
| `Install-RdpCertificate.ps1` | Run on the host: imports the bundle, binds the RDP listener to it, requires NLA over TLS. |

## Use

```sh
./make-rdp-certs.sh app-server-01.corp.example.com          # writes ./out (keep private)
```

Copy `out/app-server-01.corp.example.com.pfx` and `out/ca.pem` to the host over a protected
channel, then on the host:

```powershell
$pw = Read-Host -AsSecureString "PFX password"      # contents of out/pfx-password
.\Install-RdpCertificate.ps1 -PfxPath .\app-server-01.corp.example.com.pfx -PfxPassword $pw -CaCertPath .\ca.pem
```

Add `out/ca.pem` to Bridge's trusted CAs (`BRIDGE_EXTRA_CA_CERTS`), appending to any existing
bundle, and restart Bridge. Never copy `out/ca.key` anywhere.

## Rules

- The certificate name must equal the RDP target in the checkout exactly. An IP target needs the literal IP as CN and DNS SAN; an IP SAN alone is not enough.
- RSA on purpose: the Windows RDP listener is reliably happy only with RSA.
- A new host name needs a new certificate.
- To revert a host, point the listener back at its previous thumbprint or delete the certificate and restart Remote Desktop Services.

## Tested with

`make-rdp-certs.sh` and the install steps were run against Windows Server 2022 hosts with
Bridge 4.0.0 and bsh 0.3.1: Bridge connected with certificate verification on. This script
packages that procedure; run it on a test host first.
