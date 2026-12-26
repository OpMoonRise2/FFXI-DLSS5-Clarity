@echo off
set "clarity_backup="
set /p clarity_backup=Paste the full FFXI-Clarity-backup folder path:
if not defined clarity_backup (
  echo No path was given. The backup folder is named in the line "Installed. Backup: ..." and sits in the game folder.
  pause
  exit /b 1
)
rem A path copied "as path" has quotes round it, and one ending in a backslash would swallow the closing quote below.
set "clarity_backup=%clarity_backup:"=%"
:trim
if not defined clarity_backup goto run
if "%clarity_backup:~-1%"=="\" set "clarity_backup=%clarity_backup:~0,-1%"& goto trim
if "%clarity_backup:~-1%"==" " set "clarity_backup=%clarity_backup:~0,-1%"& goto trim
:run
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\Files\Setup.ps1" -Action Restore -Backup "%clarity_backup%" %*
pause