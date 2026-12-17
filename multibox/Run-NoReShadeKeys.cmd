@echo off
rem FFXI-DLSS5-Clarity: start a game launcher with Clarity ON but without ReShade's keyboard and mouse hooks.
rem Usage:   Run-NoReShadeKeys.cmd "<launcher.exe>" [launcher arguments]
rem Example: Run-NoReShadeKeys.cmd "C:\Windower4\Windower.exe" -p="Main"
rem
rem For Windower users whose blocked keys reach the game anyway (console text shows up in chat, a Ctrl+Space bind
rem opens the chat line). If that stops when started this way, ReShade's input hooks were letting those keys
rem past Windower. What you give up in that window: the in-game ReShade overlay key (F5 / Home) and Ctrl+F9.
rem The Ctrl+Shift+F1-F6 neural keys and the helper window (Alt+Tab, F6 / Insert there) still work.
setlocal
if "%~1"=="" (
  echo Usage: %~nx0 "C:\Windower4\Windower.exe" -p="ProfileName"
  pause
  exit /b 1
)
set "RESHADE_DISABLE_INPUT_HOOK=1"
start "" /D "%~dp1" %*
