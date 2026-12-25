@echo off
rem Opens the Clarity setup window (Files\ClaritySetup.ps1, a readable script). Nothing is installed by opening it.
rem This console stays minimised in the taskbar while the window is open and closes with it.
if not exist "%~dp0Files\ClaritySetup.ps1" (
  echo The other Clarity files are not beside this one.
  echo Extract the whole zip first: right-click it, Extract All, then start Clarity Setup.cmd in the extracted folder.
  pause
  exit /b 1
)
start "Clarity Setup" /min powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File "%~dp0Files\ClaritySetup.ps1"