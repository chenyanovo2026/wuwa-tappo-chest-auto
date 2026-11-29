@echo off
setlocal
cd /d "%~dp0"
echo Installing Wuwa Tappo chest auto-claimer...
echo.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0install.ps1"
echo.
echo Done. You can close this window.
pause
