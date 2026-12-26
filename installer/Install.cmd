@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\Files\Setup.ps1" -Action Install %*
pause
