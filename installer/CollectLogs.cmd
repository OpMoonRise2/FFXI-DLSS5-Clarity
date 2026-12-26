@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\Files\CollectLogs.ps1" %*
pause
