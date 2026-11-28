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