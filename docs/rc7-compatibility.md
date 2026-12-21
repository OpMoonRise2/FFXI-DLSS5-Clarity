# RC7 checks, 2026-12-21

Local test folder: `dist/FFXI-DLSS5-Clarity-1.3.6-rc7-TEST-ONLY` (unsigned, test only). Nothing was pushed, signed or published. v1.3.4 and v1.3.5 stay withdrawn; v1.3.3 stays latest.

## What changed from RC6

- **Windower uses the stock ReShade again.** The modified Windower build of `dxgi.dll` (Defender: Tecabans.ST!cl) is gone from the package. The key-leak fix now uses a switch that stock ReShade 6.8.0 already has: with `RESHADE_DISABLE_INPUT_HOOK` set, ReShade does not hook user32 or DirectInput at all ([dll_main.cpp](https://github.com/crosire/reshade/blob/v6.8.0/source/dll_main.cpp), lines 282-290).
- **New "Clarity <profile> - Windower" desktop shortcut.** Setup makes it after a Windower install (Options > Shortcuts can add one later). It runs `ClarityOff.exe --main`, which asks for administrator rights the way Windower does, then starts Windower with that switch set, so the game inherits it.
- **Old Windower build on disk.** If an earlier install left the withdrawn build in place, Install replaces it with the stock build and does not copy it into the backup, so Restore cannot bring it back.
- **No more "publisher could not be verified" on every launch.** Files Setup copies from its own hash-checked package now lose the download mark that the zip extraction gave them. Without this, each start from a Clarity OFF or Windower shortcut showed the Windows "Open File - Security Warning". NVIDIA files the user picks keep their own marks.

## Cost of the Windower change

In a window started from the Windower shortcut, ReShade takes no keyboard or mouse input, so the game's ReShade overlay (F5) cannot be used there. Ctrl+F9 and Ctrl+Shift+F3-F6 still work, because Clarity's add-on reads them with `GetAsyncKeyState`, which ReShade does not hook. To change overlay settings, start Windower the usual way once.

## Results, kept apart

| Where | What ran | Result |
| --- | --- | --- |
| **Binary proof (host)** | Stock 32-bit `dxgi.dll` (SHA-256 DA430E0A...) loaded in a 32-bit process with and without the switch | Without the switch, ReShade.log registers hooks for user32, dinput and dinput8. With it, those three lines are gone and the graphics hooks stay. |
| **Simulated (host, Windows 11 Home)** | 9 fixture suites: installer, editions, discovery, Setup UI, options, VanaCore, multibox matrix, two GPU drop-in runs | 253 PASS, 0 failures. Host Defender scan of the folder: no threats. |
| **Clean VM** (Windows 11 Enterprise eval 26300, real Defender with real-time and cloud protection on, signatures 1.467.109.0, standard user) | Bundle copied in, marked as downloaded from the internet, extracted, then all files marked too | No Defender detections, no files removed, on-demand scan clean. Editions 11, discovery 8, drop-in 9, multibox 7, VanaCore 9, options 5 and Setup UI 14 all pass, including "installed launcher is unmarked" for every edition. The Windower multibox row checks shortcut arguments only: UAC and the environment Windower passes on were not exercised. |
| **Clean VM, before the fix** | Starting the packaged `ClarityOff.exe` that carried the download mark | Windows showed "The publisher could not be verified... Unknown Publisher". This is what led to the unmark fix above. |
| **In game** (your PC, LSB profile on the local server, 2026-12-21) | RC7 installed over the withdrawn Windower build, game started from "Clarity LSB - Windower" | Game ReShade.log: no user32 or DirectInput hooks; Clarity effects compiled. Console text stayed out of chat, the Ctrl+Space bind ran without opening chat, Ctrl+~ opened nothing, normal chat worked, Ctrl+Shift+F4 changed the preset, Ctrl+F9 worked. The withdrawn DLL was replaced and not kept in the backup. Found: ReShade's F5 tutorial banner cannot be closed in this mode, so Install now turns it off. Alt test (same day): Altone started from "Clarity LSB Alt - OFF" (1280x720, Clarity off) ran next to the Clarity main; both moved without freezing, console text in the alt stayed out of its chat, and the main's Ctrl+Space bind (from init.txt on a fresh launch) ran without opening chat. Retail Windower (default profile, Steam PlayOnline, rc9 launcher): Clarity on, no tutorial banner, console text stayed in the console, Ctrl+Shift+F4 changed the preset, normal chat worked. Found and fixed: the launcher opened the Windower profile list for the default profile; it now passes -p="". |

## Still needed before any release

1. **In game, still open:** retail Windower (default profile).
2. **Signing.** `Clarity Setup.exe` itself is still unsigned, so the first launch from a downloaded zip still shows the Windows warning. Signing shows the publisher name, but [Microsoft says](https://learn.microsoft.com/windows/apps/package-and-deploy/code-signing-options) signing does not give instant SmartScreen trust: reputation builds over a few weeks of downloads. Individual Artifact Signing is limited to the US and Canada.
