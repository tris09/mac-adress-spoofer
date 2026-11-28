#Requires -RunAsAdministrator
<#
.SYNOPSIS
    Installiert und aktualisiert alle Skripte sowie die README.md fuer den Unwired-Bypass
    in C:\Scripts, mit Preset-Startmenue, einzeiligem Start-Funktionscheck,
    ASCII-Logo, Balkenanzeige und [M]/[R]/[O]-Steuerung.
#>

[CmdletBinding()]
param (
    [string]$TargetDir = "C:\Scripts"
)

$ErrorActionPreference = "Stop"

if (-not (Test-Path -LiteralPath $TargetDir -PathType Container)) {
    New-Item -Path $TargetDir -ItemType Directory -Force | Out-Null
}

function Write-Utf8NoBom {
    param(
        [string]$Path,
        [string]$Content
    )
    $normalized = $Content -replace "`r?`n", "`r`n"
    [System.IO.File]::WriteAllText($Path, $normalized, [System.Text.UTF8Encoding]::new($false))
    Unblock-File -LiteralPath $Path -ErrorAction SilentlyContinue
}

$spoofCode = @'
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
'@

$restoreCode = @'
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
'@

$runBypassCode = @'
#Requires -RunAsAdministrator
param(
    [Parameter(Mandatory = $true)]
    [string]$ScriptName,

    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$ScriptArgs
)

$TargetDir = "C:\Scripts"
$ScriptPath = Join-Path -Path $TargetDir -ChildPath $ScriptName
if (-not (Test-Path -LiteralPath $ScriptPath -PathType Leaf)) {
    Write-Error "Skript nicht gefunden: $ScriptPath"
    exit 1
}

Unblock-File -LiteralPath $ScriptPath -ErrorAction SilentlyContinue
powershell.exe -NoProfile -ExecutionPolicy Bypass -File $ScriptPath @ScriptArgs
'@

$watchCode = @'
#Requires -RunAsAdministrator
<#
.SYNOPSIS
    Flimmerfreier Traffic-Watcher mit Preset-Startmenue, vollstaendigem ASCII-Banner,
    Fortschrittsbalken untereinander, manueller MAC-Rotation ([M]),
    Zaehler-Reset ([R]) und Restore ([O]).
#>

[CmdletBinding()]
param (
    [string]$AdapterName = "WLAN",
    [double]$LimitDownMB = 0,
    [double]$LimitUpMB = 0,
    [int]$PollSeconds = 2,
    [string]$SpoofScriptPath = "C:\Scripts\spoof-mac.ps1",
    [string]$RestoreScriptPath = "C:\Scripts\restore-mac.ps1",
    [string]$PortalUrl = "[http://unwired.info](http://unwired.info)",
    [int]$BarWidth = 32,
    [switch]$OpenWifiWindow = $true,
    [switch]$OpenFirefoxPortal = $true
)

$ErrorActionPreference = "Stop"

function Show-Banner {
    $banner = @"
+-----------------------------------------------------+
|  |   | |\  | \        / ===  ___    ____   ___      |
|  |   | | \ |  \  /\  /   ||  |   \  |___   |   \    |
|  |   | |  \|   \/  \/    ||  |___/  |---   |    |   |
|  |   | |   |   / /\ \    ||  |  \   |____  |   /    |
|   \_/  |   |  /_/  \_\  === |   \  |____  |___/     |
|                                                     |
|  \        /   /\   =====  ____  |   |               |
|   \  /\  /   /  \    ||  /      |   |               |
|    \/  \/   /----\   ||  |      |---|               |
|    / /\ \   |    |   ||  \____  |   |               |
|   /_/  \_\  |    |   ||         |   |               |
|          MAC QUOTA WATCHER // FREE WIFI BRB         |
+-----------------------------------------------------+
"@
    Write-Host $banner -ForegroundColor Cyan
}

function Read-MbInput {
    param(
        [string]$PromptText,
        [double]$DefaultValue = 0
    )
    $raw = Read-Host "$PromptText [Standard: $DefaultValue]"
    if ([string]::IsNullOrWhiteSpace($raw)) {
        return $DefaultValue
    }
    $normalized = $raw.Trim().Replace(",", ".")
    $parsed = 0.0
    if ([double]::TryParse($normalized, [System.Globalization.NumberStyles]::Float, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$parsed)) {
        return [math]::Max(0.0, $parsed)
    }
    return $DefaultValue
}

function Select-StartPreset {
    Show-Banner
    Write-Host "Preset waehlen:`n" -ForegroundColor White
    Write-Host "  [1] BRB Standard      -> 80 MB Down / 15 MB Up" -ForegroundColor Green
    Write-Host "  [2] BRB Konservativ   -> 60 MB Down / 12 MB Up" -ForegroundColor Green
    Write-Host "  [3] Nur Download      -> 80 MB Down /  0 MB Up" -ForegroundColor Green
    Write-Host "  [4] Schnelltest       ->  3 MB Down /  0 MB Up" -ForegroundColor Yellow
    Write-Host "  [5] Benutzerdefiniert -> Eigene Limits eingeben" -ForegroundColor Cyan
    Write-Host "  [0] Beenden`n" -ForegroundColor DarkGray

    while ($true) {
        $choice = (Read-Host "Auswahl [1-5, 0]").Trim()
        switch ($choice) {
            "1" {
                $script:LimitDownMB = 80
                $script:LimitUpMB   = 15
                return $true
            }
            "2" {
                $script:LimitDownMB = 60
                $script:LimitUpMB   = 12
                return $true
            }
            "3" {
                $script:LimitDownMB = 80
                $script:LimitUpMB   = 0
                return $true
            }
            "4" {
                $script:LimitDownMB = 3
                $script:LimitUpMB   = 0
                return $true
            }
            "5" {
                $script:LimitDownMB = Read-MbInput -PromptText "Download-Limit in MB (0 = aus)" -DefaultValue 80
                $script:LimitUpMB   = Read-MbInput -PromptText "Upload-Limit in MB (0 = aus)" -DefaultValue 15
                if ($script:LimitDownMB -gt 0 -or $script:LimitUpMB -gt 0) {
                    return $true
                }
                Write-Host "Bitte mindestens ein Limit groesser als 0 angeben oder [0] zum Beenden waehlen." -ForegroundColor Yellow
            }
            "0" {
                return $false
            }
            default {
                Write-Host "Ungueltige Eingabe '$choice'. Bitte 1-5 oder 0 eingeben." -ForegroundColor Yellow
            }
        }
    }
}

if ($LimitDownMB -le 0 -and $LimitUpMB -le 0) {
    $accepted = Select-StartPreset
    if (-not $accepted) {
        Write-Host "Beendet." -ForegroundColor DarkGray
        return
    }
}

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

function Get-AdapterTrafficBytes {
    param([string]$InterfaceAlias)
    $stats = Get-NetAdapterStatistics -Name $InterfaceAlias -ErrorAction Stop
    return @{
        Down = [uint64]$stats.ReceivedBytes
        Up   = [uint64]$stats.SentBytes
    }
}

function Format-MB {
    param([uint64]$Bytes)
    return [math]::Round($Bytes / 1MB, 2)
}

function Get-StyledBar {
    param(
        [double]$Percent,
        [int]$Width = 32
    )
    $clamped = [math]::Max(0.0, [math]::Min(100.0, $Percent))
    $filled = [int][math]::Floor(($clamped / 100.0) * $Width)
    $filled = [math]::Max(0, [math]::Min($Width, $filled))

    $donePart = "=" * $filled
    $remPart  = "." * ($Width - $filled)
    $pctText  = "{0,6:N1}%" -f $clamped
    return "[|$donePart$remPart|] $pctText"
}

function Get-BarColor {
    param([double]$Percent)
    if ($Percent -ge 85.0) { return "Red" }
    if ($Percent -ge 60.0) { return "Yellow" }
    return "Green"
}

function Open-WifiSettingsWindow {
    Start-Process "ms-settings:network-wifi"
}

function Open-UrlInFirefox {
    param([string]$Url)
    $firefoxCandidates = @(
        "$env:ProgramFiles\Mozilla Firefox\firefox.exe",
        "$env:ProgramFiles (x86)\Mozilla Firefox\firefox.exe"
    )
    $firefoxExe = $firefoxCandidates | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
    if ($firefoxExe) {
        Start-Process -FilePath $firefoxExe -ArgumentList $Url
    }
    else {
        Start-Process -FilePath "firefox.exe" -ArgumentList $Url
    }
}

function Invoke-MacRotationAndPortal {
    param(
        [string]$AdapterAlias,
        [string]$ReasonText
    )

    $now = Get-Date -Format "HH:mm:ss"
    Write-Host "`n[$now] $ReasonText -> wechsle MAC-Adresse..." -ForegroundColor Magenta

    if (-not (Test-Path -LiteralPath $SpoofScriptPath -PathType Leaf)) {
        throw "Spoof-Skript nicht gefunden: $SpoofScriptPath"
    }

    & $SpoofScriptPath -AdapterName $AdapterAlias

    if ($OpenWifiWindow) {
        Write-Host "[$now] Oeffne WLAN-Fenster..." -ForegroundColor Cyan
        Open-WifiSettingsWindow
    }

    $waited = 0
    while ($waited -lt 25) {
        Start-Sleep -Seconds 1
        $waited++
        $reconn = Get-WifiAdapter -PreferredName $AdapterAlias
        if ($reconn -and $reconn.Status -eq "Up") {
            Start-Sleep -Seconds 2
            $fresh = Get-AdapterTrafficBytes -InterfaceAlias $reconn.Name
            Write-Host "[$(Get-Date -Format 'HH:mm:ss')] Neue MAC aktiv: $($reconn.MacAddress) -> Zaehler auf 0 gesetzt." -ForegroundColor Green

            if ($OpenFirefoxPortal) {
                Start-Sleep -Seconds 2
                Write-Host "[$(Get-Date -Format 'HH:mm:ss')] Oeffne '$PortalUrl' in Firefox..." -ForegroundColor Cyan
                Open-UrlInFirefox -Url $PortalUrl
            }
            return $fresh
        }
    }
    return $null
}

function Invoke-RestoreHardwareMac {
    param([string]$AdapterAlias)

    $now = Get-Date -Format "HH:mm:ss"
    Write-Host "`n[$now] Restore MAC [O] -> stelle Original-MAC her..." -ForegroundColor Yellow

    if (-not (Test-Path -LiteralPath $RestoreScriptPath -PathType Leaf)) {
        throw "Restore-Skript nicht gefunden: $RestoreScriptPath"
    }

    & $RestoreScriptPath -AdapterName $AdapterAlias

    $waited = 0
    while ($waited -lt 25) {
        Start-Sleep -Seconds 1
        $waited++
        $reconn = Get-WifiAdapter -PreferredName $AdapterAlias
        if ($reconn -and $reconn.Status -eq "Up") {
            Start-Sleep -Seconds 2
            $fresh = Get-AdapterTrafficBytes -InterfaceAlias $reconn.Name
            Write-Host "[$(Get-Date -Format 'HH:mm:ss')] Original-MAC aktiv: $($reconn.MacAddress) -> Zaehler auf 0 gesetzt." -ForegroundColor Green
            return $fresh
        }
    }
    return $null
}

$adapter = Get-WifiAdapter -PreferredName $AdapterName
if (-not $adapter) {
    throw "Kein passender WLAN-Adapter gefunden (gesucht: '$AdapterName')."
}

$activeName = $adapter.Name
$baseline = Get-AdapterTrafficBytes -InterfaceAlias $activeName
$baseDown = $baseline.Down
$baseUp   = $baseline.Up

$hasDownLimit = ($LimitDownMB -gt 0)
$hasUpLimit   = ($LimitUpMB -gt 0)

$limitDownBytes = if ($hasDownLimit) { [uint64]([math]::Round($LimitDownMB * 1MB)) } else { [uint64]0 }
$limitUpBytes   = if ($hasUpLimit)   { [uint64]([math]::Round($LimitUpMB * 1MB)) }   else { [uint64]0 }

Write-Host ("Check: Adapter={0} ({1}) | Stats=OK | Spoof={2} | Restore={3} | Limits={4}MB/{5}MB" -f $activeName, $adapter.Status, (Test-Path -LiteralPath $SpoofScriptPath -PathType Leaf), (Test-Path -LiteralPath $RestoreScriptPath -PathType Leaf), $LimitDownMB, $LimitUpMB) -ForegroundColor DarkCyan

Show-Banner
$dashboardTop = [Console]::CursorTop

while ($true) {
    $currentAdapter = Get-WifiAdapter -PreferredName $activeName
    $nowStr = Get-Date -Format "HH:mm:ss"

    try {
        [Console]::SetCursorPosition(0, $dashboardTop)
    } catch {}

    if (-not $currentAdapter -or $currentAdapter.Status -ne "Up") {
        Write-Host ("[$nowStr] Warte auf aktive WLAN-Verbindung auf '$activeName'...").PadRight(85) -ForegroundColor Yellow
    }
    else {
        $stats = Get-AdapterTrafficBytes -InterfaceAlias $currentAdapter.Name
        if ($stats.Down -lt $baseDown) { $baseDown = $stats.Down }
        if ($stats.Up -lt $baseUp)     { $baseUp = $stats.Up }

        $usedDownBytes = $stats.Down - $baseDown
        $usedUpBytes   = $stats.Up - $baseUp
        $usedDownMB    = Format-MB -Bytes $usedDownBytes
        $usedUpMB      = Format-MB -Bytes $usedUpBytes

        $pctDown = if ($hasDownLimit) { ($usedDownBytes / [double]$limitDownBytes) * 100.0 } else { 0.0 }
        $pctUp   = if ($hasUpLimit)   { ($usedUpBytes / [double]$limitUpBytes) * 100.0 }     else { 0.0 }

        Write-Host ("Zeit: $nowStr | Adapter: $($currentAdapter.Name) | MAC: $($currentAdapter.MacAddress)").PadRight(85) -ForegroundColor Gray
        Write-Host "-------------------------------------------------------------------" -ForegroundColor DarkGray

        Write-Host "1) DOWNLOAD (eingehender Traffic zum Limit):".PadRight(85) -ForegroundColor White
        if ($hasDownLimit) {
            $barDown = Get-StyledBar -Percent $pctDown -Width $BarWidth
            $colDown = Get-BarColor -Percent $pctDown
            Write-Host ("   $barDown   $usedDownMB MB / $LimitDownMB MB").PadRight(85) -ForegroundColor $colDown
        }
        else {
            Write-Host ("   [Kein Download-Limit gesetzt]   Aktuell: $usedDownMB MB").PadRight(85) -ForegroundColor DarkCyan
        }

        Write-Host "".PadRight(85)
        Write-Host "2) UPLOAD (ausgehender Traffic zum Limit):".PadRight(85) -ForegroundColor White
        if ($hasUpLimit) {
            $barUp = Get-StyledBar -Percent $pctUp -Width $BarWidth
            $colUp = Get-BarColor -Percent $pctUp
            Write-Host ("   $barUp   $usedUpMB MB / $LimitUpMB MB").PadRight(85) -ForegroundColor $colUp
        }
        else {
            Write-Host ("   [Kein Upload-Limit gesetzt]     Aktuell: $usedUpMB MB").PadRight(85) -ForegroundColor DarkCyan
        }

        Write-Host "-------------------------------------------------------------------" -ForegroundColor DarkGray
        Write-Host "[M] Spoof + 0   |   [R] Reset 0   |   [O] Restore MAC   |   [Strg+C] Ende".PadRight(85) -ForegroundColor Cyan

        $manualSpoof   = $false
        $manualReset   = $false
        $manualRestore = $false
        while ([Console]::KeyAvailable) {
            $keyInfo = [Console]::ReadKey($true)
            if ($keyInfo.Key -eq [ConsoleKey]::M)     { $manualSpoof = $true }
            elseif ($keyInfo.Key -eq [ConsoleKey]::R) { $manualReset = $true }
            elseif ($keyInfo.Key -eq [ConsoleKey]::O) { $manualRestore = $true }
        }

        if ($manualRestore -and -not $manualSpoof) {
            $fresh = Invoke-RestoreHardwareMac -AdapterAlias $currentAdapter.Name
            if ($fresh) {
                $baseDown = $fresh.Down
                $baseUp   = $fresh.Up
            }
            else {
                $nowStats = Get-AdapterTrafficBytes -InterfaceAlias $currentAdapter.Name
                $baseDown = $nowStats.Down
                $baseUp   = $nowStats.Up
            }
            try { [Console]::SetCursorPosition(0, $dashboardTop) } catch {}
        }
        elseif ($manualReset -and -not $manualSpoof) {
            $baseDown = $stats.Down
            $baseUp   = $stats.Up
            Write-Host "`n[$nowStr] Zaehler manuell auf 0 gesetzt (MAC unveraendert)." -ForegroundColor Green
            Start-Sleep -Seconds 1
            try { [Console]::SetCursorPosition(0, $dashboardTop) } catch {}
        }

        $downExceeded = $hasDownLimit -and ($usedDownBytes -ge $limitDownBytes)
        $upExceeded   = $hasUpLimit -and ($usedUpBytes -ge $limitUpBytes)

        if ($manualSpoof -or $downExceeded -or $upExceeded) {
            $reason = if ($manualSpoof) { "Manueller MAC-Spoof [M]" }
                      elseif ($downExceeded -and $upExceeded) { "Download- & Upload-Limit" }
                      elseif ($downExceeded) { "Download-Limit ($LimitDownMB MB)" }
                      else { "Upload-Limit ($LimitUpMB MB)" }

            $fresh = Invoke-MacRotationAndPortal -AdapterAlias $currentAdapter.Name -ReasonText $reason
            if ($fresh) {
                $baseDown = $fresh.Down
                $baseUp   = $fresh.Up
            }
            else {
                $nowStats = Get-AdapterTrafficBytes -InterfaceAlias $currentAdapter.Name
                $baseDown = $nowStats.Down
                $baseUp   = $nowStats.Up
            }
            try { [Console]::SetCursorPosition(0, $dashboardTop) } catch {}
        }
    }

    $steps = [math]::Max(1, [int](($PollSeconds * 1000) / 200))
    for ($i = 0; $i -lt $steps; $i++) {
        Start-Sleep -Milliseconds 200
        if ([Console]::KeyAvailable) {
            $peek = [Console]::ReadKey($true)
            if ($peek.Key -eq [ConsoleKey]::M -or $peek.Key -eq [ConsoleKey]::R -or $peek.Key -eq [ConsoleKey]::O) {
                break
            }
        }
    }
}
'@

$readmeCode = @'
# UNWIRED WATCH // Free Wifi BRB Suite

Skriptsammlung unter C:\Scripts zur Ueberwachung von Download- und Upload-Traffic sowie automatischem MAC-Wechsel (Administratorrechte erforderlich).

## Dateien
- setup-unwired-suite.ps1 - Legt alle Skripte und diese README.md neu an.
- watch-mac-quota.ps1 - Live-Monitor mit Preset-Startmenue, einzeiligem Start-Funktionscheck, ASCII-Banner, Fortschrittsbalken, automatischem MAC-Wechsel, WLAN-Einstellungen und Firefox-Start ([http://unwired.info](http://unwired.info)).
- spoof-mac.ps1 - Setzt eine zufaellige lokal verwaltete MAC-Adresse und startet den Adapter neu.
- restore-mac.ps1 - Entfernt NetworkAddress aus der Registry und stellt die Hardware-MAC wieder her.
- run-bypass.ps1 - Hilfsstarter fuer Skripte in C:\Scripts.

## Startbefehle (Admin-PowerShell / CMD)
- Startmenue: powershell.exe -NoExit -ExecutionPolicy Bypass -File C:\Scripts\watch-mac-quota.ps1 -AdapterName "WLAN"
- Standard (80 MB Down / 15 MB Up): powershell.exe -NoExit -ExecutionPolicy Bypass -File C:\Scripts\watch-mac-quota.ps1 -AdapterName "WLAN" -LimitDownMB 80 -LimitUpMB 15
- Schnelltest (3 MB Down): powershell.exe -NoExit -ExecutionPolicy Bypass -File C:\Scripts\watch-mac-quota.ps1 -AdapterName "WLAN" -LimitDownMB 3 -LimitUpMB 0
- Restore MAC: powershell.exe -NoExit -ExecutionPolicy Bypass -File C:\Scripts\restore-mac.ps1 -AdapterName "WLAN"

## Tasten im laufenden Watcher
- [M] - Sofort neue MAC spoofen, Adapter neu starten und Zaehler auf 0 setzen.
- [R] - Zaehler manuell auf 0 setzen (ohne MAC-Wechsel).
- [O] - Original-MAC (Hardware-MAC) wiederherstellen und Zaehler auf 0 setzen.
- [Strg+C] - Ueberwachung beenden.
'@

Write-Utf8NoBom -Path (Join-Path $TargetDir "spoof-mac.ps1") -Content $spoofCode
Write-Utf8NoBom -Path (Join-Path $TargetDir "restore-mac.ps1") -Content $restoreCode
Write-Utf8NoBom -Path (Join-Path $TargetDir "run-bypass.ps1") -Content $runBypassCode
Write-Utf8NoBom -Path (Join-Path $TargetDir "watch-mac-quota.ps1") -Content $watchCode
Write-Utf8NoBom -Path (Join-Path $TargetDir "README.md") -Content $readmeCode

Write-Host "Alle Skripte und README.md erfolgreich in '$TargetDir' angelegt/aktualisiert." -ForegroundColor Green