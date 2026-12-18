<#
.SYNOPSIS
  Installs a certificate for the Remote Desktop listener and requires NLA over TLS.

.DESCRIPTION
  Imports a PKCS#12 bundle into LocalMachine\My, trusts the issuing CA locally, binds the
  RDP-Tcp listener to the new certificate, and turns on Network Level Authentication with the
  TLS security layer. Run it on the Windows host, in an elevated PowerShell session.
  Create the bundle with make-rdp-certs.sh. Its subject and DNS name must equal the host name
  that checkouts use as the RDP target.

.EXAMPLE
  $pw = Read-Host -AsSecureString "PFX password"
  .\Install-RdpCertificate.ps1 -PfxPath .\app-server-01.corp.example.com.pfx -PfxPassword $pw -CaCertPath .\ca.pem
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory)] [string] $PfxPath,
  [Parameter(Mandatory)] [securestring] $PfxPassword,
  [Parameter(Mandatory)] [string] $CaCertPath
)
$ErrorActionPreference = 'Stop'

$cert = Import-PfxCertificate -FilePath $PfxPath -CertStoreLocation Cert:\LocalMachine\My -Password $PfxPassword -Exportable:$false

# Trust the private CA locally (helps local tooling validate the chain).
$ca = [System.Security.Cryptography.X509Certificates.X509Certificate2]::new((Resolve-Path $CaCertPath).Path)
$store = New-Object System.Security.Cryptography.X509Certificates.X509Store('Root', 'LocalMachine')
$store.Open('ReadWrite'); $store.Add($ca); $store.Close()

# Bind the RDP listener to the new certificate.
$ts = Get-CimInstance -Namespace root\cimv2\TerminalServices -ClassName Win32_TSGeneralSetting -Filter "TerminalName='RDP-Tcp'"
Set-CimInstance -InputObject $ts -Property @{ SSLCertificateSHA1Hash = $cert.Thumbprint }

# NLA on and the TLS security layer. These two are read-only properties; they change through methods.
$null = Invoke-CimMethod -InputObject $ts -MethodName SetUserAuthenticationRequired -Arguments @{ UserAuthenticationRequired = 1 }
$null = Invoke-CimMethod -InputObject $ts -MethodName SetSecurityLayer -Arguments @{ SecurityLayer = 2 }

$ts2 = Get-CimInstance -Namespace root\cimv2\TerminalServices -ClassName Win32_TSGeneralSetting -Filter "TerminalName='RDP-Tcp'"
"RDP-Tcp certificate thumbprint: $($ts2.SSLCertificateSHA1Hash)  NLA=$($ts2.UserAuthenticationRequired)  SecurityLayer=$($ts2.SecurityLayer)"
"Installed: $($cert.Subject)  NotAfter=$($cert.NotAfter)"
