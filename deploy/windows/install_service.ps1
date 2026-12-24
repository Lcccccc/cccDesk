param(
    [Parameter(Mandatory = $true)][string]$AppDir,
    [Parameter(Mandatory = $true)][string]$UserConfig,
    [string]$IdServer = "",
    [string]$RelayServer = "",
    [string]$ServerKey = ""
)

$ErrorActionPreference = "SilentlyContinue"
$serviceName = "RustDesk"
$exe = Join-Path $AppDir "rustdesk.exe"
if (-not (Test-Path $exe)) {
    Write-Error "rustdesk.exe not found in $AppDir"
    exit 1
}

# Stop the previous service and any running app/server processes before replacing files.
sc.exe stop $serviceName | Out-Null
Start-Sleep -Milliseconds 800
sc.exe delete $serviceName | Out-Null
taskkill /F /IM rustdesk.exe | Out-Null
Start-Sleep -Milliseconds 800

# The RustDesk service runs as LocalSystem and reads its configuration from the
# LocalService profile. Preserve an existing service configuration on upgrades;
# on the first service install, import the current user's configuration so the
# device ID and server settings stay unchanged.
$serviceConfigDir = Join-Path $env:SystemRoot "ServiceProfiles\LocalService\AppData\Roaming\RustDesk\config"
New-Item -ItemType Directory -Force -Path $serviceConfigDir | Out-Null
$serviceToml = Join-Path $serviceConfigDir "RustDesk.toml"
$serviceToml2 = Join-Path $serviceConfigDir "RustDesk2.toml"
if (-not (Test-Path $serviceToml)) {
    $userToml = Join-Path $UserConfig "RustDesk.toml"
    $userToml2 = Join-Path $UserConfig "RustDesk2.toml"
    if (Test-Path $userToml) {
        Copy-Item -Force $userToml $serviceToml
        if (Test-Path $userToml2) {
            Copy-Item -Force $userToml2 $serviceToml2
        }
    } elseif ($IdServer -ne "") {
        $idEsc = $IdServer.Replace("'", "''")
        $relayEsc = $RelayServer.Replace("'", "''")
        $keyEsc = $ServerKey.Replace("'", "''")
        $toml = @"
rendezvous_server = '$idEsc'
nat_type = 1
serial = 0
unlock_pin = ''

[options]
custom-rendezvous-server = '$idEsc'
relay-server = '$relayEsc'
key = '$keyEsc'
api-server = 'https://rustdesk.com'
allow-auto-update = 'N'
"@
        [System.IO.File]::WriteAllText($serviceToml2, $toml, (New-Object System.Text.UTF8Encoding($false)))
    }
}

# Make sure LocalService can read/write the imported configuration.
icacls $serviceConfigDir /grant "*S-1-5-19:(OI)(CI)F" /T | Out-Null

# Remove the old service entry if Windows has not finished deleting it yet.
for ($i = 0; $i -lt 10; $i++) {
    if (-not (Get-Service -Name $serviceName -ErrorAction SilentlyContinue)) { break }
    Start-Sleep -Milliseconds 500
}
Get-Service -Name $serviceName -ErrorAction SilentlyContinue | Stop-Service -Force -ErrorAction SilentlyContinue
sc.exe delete $serviceName | Out-Null
Start-Sleep -Milliseconds 500

New-Service -Name $serviceName -BinaryPathName ('"' + $exe + '" --service') -DisplayName "Ccc Desk Service" -StartupType Automatic -ErrorAction Stop | Out-Null
sc.exe description $serviceName "Ccc Desk remote desktop service" | Out-Null

# Allow direct/P2P connections through Windows Firewall.
netsh advfirewall firewall delete rule name="Ccc Desk Service" | Out-Null
netsh advfirewall firewall add rule name="Ccc Desk Service" dir=in action=allow program="$exe" enable=yes | Out-Null
netsh advfirewall firewall add rule name="Ccc Desk Service" dir=out action=allow program="$exe" enable=yes | Out-Null

Start-Sleep -Milliseconds 500
sc.exe start $serviceName | Out-Null
exit 0
