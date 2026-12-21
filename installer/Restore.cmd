@echo off
set /p clarity_backup=Paste the full FFXI-Clarity-backup folder path: 
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy AllSigned -File "%~dp0Setup.ps1" -Action Restore -Backup "%clarity_backup%" %*
pause
