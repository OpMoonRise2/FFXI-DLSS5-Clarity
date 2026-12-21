@echo off
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy AllSigned -File "%~dp0Setup.ps1" -Action Install -DesktopShortcuts %*
pause
