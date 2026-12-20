@echo off
rem FFXI-DLSS5-Clarity: start a game launcher with Clarity switched OFF for the game windows it starts.
rem Usage:   Run-ClarityOff.cmd "<launcher.exe>" [launcher arguments]
rem Example: Run-ClarityOff.cmd "C:\Windower4\Windower.exe" -p="Alts"
rem
rem How it works: ReShade (dxgi.dll beside pol.exe or the loader) reads RESHADE_BASE_PATH_OVERRIDE when the game
rem window opens. It then loads its settings from the off\ folder here: no effects, and no add-ons there, so no
rem DLSS feed and no "DLSS 5 Feed host" window. Game windows started any other way keep Clarity on.
rem Nothing is changed on disk, and closing that game window ends it.
setlocal
if "%~1"=="" (
  echo Usage: %~nx0 "C:\Windower4\Windower.exe" -p="ProfileName"
  echo Starts the launcher so the game windows it opens run without FFXI-DLSS5-Clarity.
  pause
  exit /b 1
)
set "RESHADE_BASE_PATH_OVERRIDE=%~dp0off"
rem No ReShade add-ons at all (belt and braces: off\ holds none), and no ReShade keyboard and mouse hooks.
set "RESHADE_DISABLE_NETWORK_HOOK=1"
set "RESHADE_DISABLE_INPUT_HOOK=1"
start "" /D "%~dp1" %*
