@echo off
rem Pond Night Terminal - wieder entfernen (Doppelklick).
set "PSModulePath="
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0uninstall.ps1" %*
echo.
pause
