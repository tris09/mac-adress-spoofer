#Requires -RunAsAdministrator
<#
.SYNOPSIS
    Entfernt die gespoofte MAC-Adresse (NetworkAddress) und stellt die Hardware-MAC her.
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
$targetGuid = Format-GuidBraced -GuidValue ([string]$adapter.InterfaceGuid)
$netClassKey = "HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e972-e325-11ce-bfc1-08002be10318}"
$matchedKey = Get-ChildItem -Path $netClassKey -ErrorAction SilentlyContinue | Where-Object {
    $props = Get-ItemProperty -Path $_.PSPath -ErrorAction SilentlyContinue
    $null -ne $props.NetCfgInstanceId -and (Format-GuidBraced -GuidValue ([string]$props.NetCfgInstanceId)) -eq $targetGuid
}

if ($matchedKey) {
    $existing = Get-ItemProperty -Path $matchedKey.PSPath -Name "NetworkAddress" -ErrorAction SilentlyContinue
    if ($null -ne $existing -and $null -ne $existing.NetworkAddress) {
        Remove-ItemProperty -Path $matchedKey.PSPath -Name "NetworkAddress" -ErrorAction SilentlyContinue
        Write-Host "[$(Get-Date -Format 'HH:mm:ss')] NetworkAddress entfernt." -ForegroundColor Cyan
    }
}

Disable-NetAdapter -Name $targetName -Confirm:$false
Start-Sleep -Seconds 2
Enable-NetAdapter -Name $targetName -Confirm:$false
Start-Sleep -Seconds 3
$restored = Get-WifiAdapter -PreferredName $targetName
Write-Host "[$(Get-Date -Format 'HH:mm:ss')] Aktive MAC: $($restored.MacAddress)" -ForegroundColor Green