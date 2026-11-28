### TLDR: Windows 11 Powershell-Script collection for simple mac-adress spoofing.

* Manual spoofer script
* Manual mac-restore script
* UI, up-downstream based automatic spoofer for easier handling (additional Tampermonkey script for Browser recommended)





(German)

# UNWIRED WATCH // Free Wifi BRB Suite

Skriptsammlung unter C:\\Scripts zur Ueberwachung von Download- und Upload-Traffic sowie automatischem MAC-Wechsel (Administratorrechte erforderlich).

## Dateien

* setup-unwired-suite.ps1 - Legt alle Skripte und diese README.md neu an.
* watch-mac-quota.ps1 - Live-Monitor mit Preset-Startmenue, einzeiligem Start-Funktionscheck, ASCII-Banner, Fortschrittsbalken, automatischem MAC-Wechsel, WLAN-Einstellungen und Firefox-Start ([http://unwired.info](http://unwired.info)).
* spoof-mac.ps1 - Setzt eine zufaellige lokal verwaltete MAC-Adresse und startet den Adapter neu.
* restore-mac.ps1 - Entfernt NetworkAddress aus der Registry und stellt die Hardware-MAC wieder her.
* run-bypass.ps1 - Hilfsstarter fuer Skripte in C:\\Scripts.

## Startbefehle (Admin-PowerShell / CMD)

* Startmenue: powershell.exe -NoExit -ExecutionPolicy Bypass -File C:\\Scripts\\watch-mac-quota.ps1 -AdapterName "WLAN"
* Standard (80 MB Down / 15 MB Up): powershell.exe -NoExit -ExecutionPolicy Bypass -File C:\\Scripts\\watch-mac-quota.ps1 -AdapterName "WLAN" -LimitDownMB 80 -LimitUpMB 15
* Schnelltest (3 MB Down): powershell.exe -NoExit -ExecutionPolicy Bypass -File C:\\Scripts\\watch-mac-quota.ps1 -AdapterName "WLAN" -LimitDownMB 3 -LimitUpMB 0
* Restore MAC: powershell.exe -NoExit -ExecutionPolicy Bypass -File C:\\Scripts\\restore-mac.ps1 -AdapterName "WLAN"

## Tasten im laufenden Watcher

* \[M] - Sofort neue MAC spoofen, Adapter neu starten und Zaehler auf 0 setzen.
* \[R] - Zaehler manuell auf 0 setzen (ohne MAC-Wechsel).
* \[O] - Original-MAC (Hardware-MAC) wiederherstellen und Zaehler auf 0 setzen.
* \[Strg+C] - Ueberwachung beenden.

