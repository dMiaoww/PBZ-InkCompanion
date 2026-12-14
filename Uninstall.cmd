@echo off
setlocal DisableDelayedExpansion
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -STA -ExecutionPolicy RemoteSigned -File "%~dp0Setup.ps1" -Mode Uninstall
set "rc=%errorlevel%"
pause
exit /b %rc%
