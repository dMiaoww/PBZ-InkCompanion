@echo off
setlocal DisableDelayedExpansion
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -ExecutionPolicy RemoteSigned -File "%~dp0InkVoice.ps1"
if errorlevel 1 (
    echo Voice is optional. Subtitles can still work without it.
    pause
    exit /b 1
)
exit /b 0
