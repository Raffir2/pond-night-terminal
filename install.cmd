@echo off
rem Pond Night Terminal - Installer starten (Doppelklick). Keine Adminrechte noetig.
rem (PSModulePath leeren: aus einem PowerShell-7-Fenster gestartet faende Windows PowerShell sonst seine Module nicht)
set "PSModulePath="
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0install.ps1" %*
echo.
pause
