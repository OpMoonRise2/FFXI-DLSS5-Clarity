@echo off
rem Opens the Clarity setup window (ClaritySetup.ps1, a readable script). Nothing is installed by opening it.
rem This console stays minimised in the taskbar while the window is open and closes with it.
start "Clarity Setup" /min powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File "%~dp0ClaritySetup.ps1"
