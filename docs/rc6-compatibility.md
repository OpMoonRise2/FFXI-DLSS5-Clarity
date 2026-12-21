# RC6 compatibility checks, 2026-12-21

The local test folder is dist/FFXI-DLSS5-Clarity-1.3.6-rc6-TEST-ONLY. No production ZIP or signed candidate exists. No live client or account was launched.

| Host check | Observed outcome |
| --- | --- |
| Retail, Ashita, PhoenixXI, HorizonXI, VanaCore DX8 direct and scripted | Temporary profile selection, user-provided DLL import, stock ReShade copy and restore passed. GPU and profile inputs were simulated. |
| VanaCore DX9, DX11, DX12 | Installation refused before import. |
| Retail, Ashita, PhoenixXI, HorizonXI, VanaCore scripted | Three inert processes overlapped per test. The main inherited no overrides. Both alts got the OFF folder and input and network hook settings. Profile arguments and working directories matched. |
| Direct VanaCore INI | Launcher-managed login. ON and OFF links refused. No independent GUI multibox support verified. |
| Windower | Relative loader path was being resolved twice. Fixed the GUI to reuse discovery and support XML 1.1 headers. The GUI now reaches the intentional Windower hold without writing. Host checked shortcut arguments only. |
| Windows 11 Home | 203 PASS lines across 9 logs. One old dgVoodoo 2.87.2 upgrade case skipped. No threats reported by Defender on the folder. |

The installed Windower default profile and LSB point at different game folders. A shared-target alt shortcut cannot be inferred from those two names. No passwords or account settings were copied.

## Windower candidate and validation limits

Stock ReShade 6.8.0 [source](https://github.com/crosire/reshade/blob/v6.8.0/source/dll_main.cpp) checks RESHADE_DISABLE_INPUT_HOOK before registering user32 and DirectInput. Stock dxgi.dll contains the setting. The Windower matrix applies it to the fixture main process only when elevated. This is a test hypothesis. Released shortcuts do not implement that main-process change. Check overlay controls, console typing, Ctrl+Space, Ctrl+tilde, normal chat, main rendering and simultaneous alt rendering in game before restoring support. Do not ship the quarantined DLL.

## Identity

- Manifest SHA-256 024663D7859EF8D279831785FDA6083E168667E99138F45E02391E2013AB7216
- Setup SHA-256 FD9ED6146F45922037E28F279F2114668FF19D5D7C68412F96E6A3C0156EB828
- Stock dxgi.dll SHA-256 DA430E0A9C6EECEFA0D1B27D05E16C426FB5D04E808B194D914EAAC4B31BC0F8
- Windows 11 Enterprise Evaluation ISO from Microsoft, build 26300.9457. Local SHA-256 BC3F24086EBADC94489066B5AD78089E2CF5C3491E90E790BB81A2B199C10E38
