@echo off
rem FFXI-DLSS5-Clarity: start a game launcher with Clarity ON but without ReShade's keyboard and mouse hooks.
rem Usage:   Run-NoReShadeKeys.cmd "<launcher.exe>" [launcher arguments]
rem Example: Run-NoReShadeKeys.cmd "C:\Games\MyServer\launcher.exe"
rem
rem For launchers that do NOT ask for administrator rights. Windower does: use "Start <profile> - Clarity on.cmd"
rem in this folder for it (Install.cmd writes one per profile), because Windows drops this setting at the
rem administrator prompt. What you give up in that window: the in-game ReShade overlay key (F5 / Home) and Ctrl+F9.
rem The Ctrl+Shift+F1-F6 neural keys and the helper window (Alt+Tab, F6 / Insert there) still work.
setlocal
if "%~1"=="" (
  echo Usage: %~nx0 "C:\Games\MyServer\launcher.exe" [launcher arguments]
  echo For Windower use "Start <profile> - Clarity on.cmd" in this folder instead.
  pause
  exit /b 1
)
if /i "%~nx1"=="Windower.exe" (
  echo Windower asks for administrator rights, and Windows drops this setting at that prompt.
  echo Start the profile with "Start <profile> - Clarity on.cmd" in this folder instead. Install.cmd writes it.
  pause
  exit /b 1
)
set "RESHADE_DISABLE_INPUT_HOOK=1"
start "" /D "%~dp1" %*
