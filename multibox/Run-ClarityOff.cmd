@echo off
rem FFXI-DLSS5-Clarity: start a game launcher with Clarity switched OFF for the game windows it starts.
rem Usage:   Run-ClarityOff.cmd "<launcher.exe>" [launcher arguments]
rem Example: Run-ClarityOff.cmd "C:\Ashita\Ashita-cli.exe" alt.ini
rem Windower: use the "Start <profile> - Clarity off.cmd" that Install.cmd -OffProfile writes; it asks for
rem administrator access first and then calls this file.
rem
rem How it works: ReShade (dxgi.dll beside pol.exe or the loader) reads RESHADE_BASE_PATH_OVERRIDE when the game
rem window opens. It then loads its settings from the off\ folder here: no effects, and no add-ons there, so no
rem DLSS feed and no "DLSS 5 Feed host" window. Game windows started any other way keep Clarity on.
rem Nothing is changed on disk, and closing that game window ends it.
setlocal
if "%~1"=="" (
  echo Usage: %~nx0 "C:\Ashita\Ashita-cli.exe" alt.ini
  echo Starts the launcher so the game windows it opens run without FFXI-DLSS5-Clarity.
  pause
  exit /b 1
)
rem Windower runs as administrator. Started from a window that is not, Windows gives it a fresh environment at
rem the administrator prompt, so the settings below never reach the game and the window runs WITH Clarity.
rem Refuse that case instead of starting a window that silently has Clarity on.
if /i "%~nx1"=="Windower.exe" (
  "%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NonInteractive -Command "if ([Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {exit 0} else {exit 1}"
  if errorlevel 1 (
    echo Windower runs as administrator, and Windows drops the Clarity-off setting at the administrator prompt.
    echo Start the profile with "Start <profile> - Clarity off.cmd" in this folder instead.
    echo Install.cmd -Windower "C:\Windower4" -OffProfile "<profile>" writes it. See README.md, Multiboxing.
    pause
    exit /b 1
  )
)
set "RESHADE_BASE_PATH_OVERRIDE=%~dp0off"
rem off\ holds no add-ons and an empty preset. No ReShade keyboard and mouse hooks either. (The NETWORK_HOOK line
rem only matters to ReShade builds that know it; it does no harm in the others.)
set "RESHADE_DISABLE_NETWORK_HOOK=1"
set "RESHADE_DISABLE_INPUT_HOOK=1"
start "" /D "%~dp1" %*
