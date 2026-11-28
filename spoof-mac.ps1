#Requires -RunAsAdministrator
<#
.SYNOPSIS
    Setzt eine zufaellige, lokal verwaltete Unicast-MAC-Adresse fuer den WLAN-Adapter
    und startet den Adapter neu.
#>

[CmdletBinding()]
param (
    [string]$AdapterName = "WLAN"
)

$ErrorActionPreference = "Stop"

function Get-WifiAdapter {
    param([string]$PreferredName)
    $adapter = Get-NetAdapter -Name $PreferredName -ErrorAction SilentlyContinue
    if (-not $adapter) {
        $adapter = Get-NetAdapter -ErrorAction SilentlyContinue |
            Where-Object {
                $_.InterfaceDescription -match "Wi-Fi|Wireless|WLAN|802\.11|RZ616|MediaTek" -or
                $_.Name -match "Wi-Fi|WLAN"
            } |
            Select-Object -First 1
    }
    return $adapter
}

function New-RandomLocallyAdministeredMac {
    $firstByteChoices = @(0x02, 0x06, 0x0A, 0x0E)
    $b1 = $firstByteChoices | Get-Random
    $bytes = @($b1)
    for ($i = 1; $i -lt 6; $i++) {
        $bytes += (Get-Random -Minimum 0 -Maximum 256)
    }
    return (($bytes | ForEach-Object { $_.ToString("X2") }) -join "")
}

function Format-GuidBraced {
    param([string]$GuidValue)
    $clean = $GuidValue.Trim("{}").ToUpper()
    return "{$clean}"
}

$adapter = Get-WifiAdapter -PreferredName $AdapterName
if (-not $adapter) {
    throw "Kein passender WLAN-Adapter gefunden (gesucht: '$AdapterName')."
}

$targetName = $adapter.Name
$oldMac = $adapter.MacAddress
$newMac = New-RandomLocallyAdministeredMac
$targetGuid = Format-GuidBraced -GuidValue ([string]$adapter.InterfaceGuid)

$netClassKey = "HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e972-e325-11ce-bfc1-08002be10318}"
$matchedKey = Get-ChildItem -Path $netClassKey -ErrorAction SilentlyContinue | Where-Object {
    $props = Get-ItemProperty -Path $_.PSPath -ErrorAction SilentlyContinue
    $null -ne $props.NetCfgInstanceId -and (Format-GuidBraced -GuidValue ([string]$props.NetCfgInstanceId)) -eq $targetGuid
}

if (-not $matchedKey) {
    throw "Registry-Eintrag fuer Adapter '$targetName' ($targetGuid) nicht gefunden."
}

Set-ItemProperty -Path $matchedKey.PSPath -Name "NetworkAddress" -Value $newMac

Write-Host "[$(Get-Date -Format 'HH:mm:ss')] MAC: $oldMac -> $newMac ($targetName)" -ForegroundColor Cyan
Disable-NetAdapter -Name $targetName -Confirm:$false
Start-Sleep -Seconds 2
Enable-NetAdapter -Name $targetName -Confirm:$false
Write-Host "[$(Get-Date -Format 'HH:mm:ss')] Adapter neu gestartet." -ForegroundColor Green