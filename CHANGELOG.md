# Changes

- **1.3.8**
  - **Fixes a video memory leak.** If your graphics card ran out of memory while Clarity was starting, Clarity kept
    asking for more and never gave back what it already had. Now it gives the memory back and turns the DLSS 5 effect off.
    The game keeps running.
  - Clarity checks how much video memory is free before it starts DLSS 5, and writes it in `OptiScaler.log`.
  - **Ctrl+Shift+F1 to F6** only work while your main's window or its DLSS 5 Feed host window is in front. Before, pressing
    them in any window changed your main.
  - Only `host64\winmm.dll` changed. Setup is the same as in 1.3.7.

- **1.3.7**
  - **VanaCore on DirectX 8 works.** 1.3.6 put a file in the wrong folder, so the game never loaded Clarity.
  - **Clarity Setup is easier to read.** Every screen and message is rewritten, and no PowerShell window opens behind it.
  - **Shortcuts are always named ON or OFF.** On Windower, the main's shortcut used to end in "- Windower". Setup replaces
    the old one.
  - **Options > Shortcuts** shows your profiles right away. Before, the list was empty until you changed tabs.
    CatsEyeXI's VanaCore profiles aren't in it anymore, because they can only start from their own launcher.
  - The **Scan folder** button is now called **Game not found?** It does the same thing.
  - `Install.cmd` on Windower now makes the ON and OFF desktop shortcuts too.
  - ReShade's "press F5 to start the tutorial" banner no longer shows up after a new install.
  - The README is rewritten. The technical parts are now in [TECHNICAL.md](TECHNICAL.md).

- **1.3.6** Replaces the withdrawn 1.3.4 and 1.3.5. Windower uses the stock ReShade again: start your main from
  the **Clarity <profile> - Windower** desktop shortcut, which keeps Windower console text and binds out of the game
  (tested on retail, a private server, and a main with an OFF alt). Install replaces the flagged 1.3.4/1.3.5
  Windower `dxgi.dll` and keeps no copy. Installed launchers no longer show "publisher could not be verified" on
  every start. The OFF and Windower shortcuts start Windower's default profile directly. ReShade's F5 tutorial
  banner is turned off on Windower installs. Includes the 1.3.5 VanaCore detection. Not code-signed yet.

- **1.3.5** Setup now finds CatsEyeXI VanaCore profiles without a start script or bootloader.
  Scan the client or its Vanacore folder. Setup explains why DX12, DX11 and DX9 cannot load Clarity.
  Only DirectX 8 (game's) is a candidate. In-game compatibility remains unverified.

- **1.3.4** (Windower build of the game's ReShade, multibox launchers; installer, tests and README; settings as
  1.3.3). Both from a retail Windower multiboxer's reports.
  - **Windower blocks keys again.** With Clarity loaded, text typed in Windower's console also appeared in the
    game's chat line, and Windower binds reached the game (Ctrl+Space bound to jump opened chat; Ctrl+tilde did
    it now and then). Cause: Windower stops FFXI from installing its own keyboard hook by checking that the
    `SetWindowsHookEx` call comes from the game. ReShade, which loads later, hooks `SetWindowsHookEx` too and sits
    in front of Windower, so Windower saw ReShade as the caller and let FFXI's hook in. That hook sees every key
    before Windower can filter it. Windower installs now get `payload\windower\dxgi.dll`: the shipped ReShade with
    its two `SetWindowsHookEx` exports renamed so it never hooks that function (two bytes; made by
    `tools\Patch-ReShadeForWindower.ps1`). Ashita, HorizonXI, Phoenix and plain retail keep the stock build. Run
    `Install.cmd` again on Windower (on retail with `-Windower "<your Windower folder>"`); it swaps the file (backed
    up). Later runs without `-Windower` keep the Windower build.
  - **Multiboxing: Clarity on the main window, off on the alts**, from one PlayOnline or loader folder. New
    `FFXI-Clarity-multibox\Run-ClarityOff.cmd` starts a launcher so the game windows it opens run without Clarity
    (no effects, no add-ons, no helper), through ReShade's `RESHADE_BASE_PATH_OVERRIDE`. Nothing on disk is
    switched, so main and alt windows run side by side. On Windower, `Install.cmd -OffProfile "<profile>"` writes a
    `Start <profile> - Clarity off.cmd` for each named profile and leaves those profiles out of the `settings.xml`
    changes and the one-3D-size rule, so a high-resolution main profile and a low-resolution alt profile in one
    folder are no longer refused. See [Multiboxing](README.md#multiboxing).
- **1.3.3** (installer, tests and README; same binaries and settings as 1.3.2): **refuses the Ashita root folder.**
  Extracted into the Ashita root (the folder with `Ashita-cli.exe`, `addons\`, `config\` and `bootloader\`) instead
  of `bootloader\`, 1.3.2 passed `Check.cmd`, `Install.cmd` and the host self-test, but the game, which starts from
  `bootloader\`, never loaded anything: it ran with no DLSS or neural effect
  ([#20](https://github.com/OpMoonRise2/FFXI-DLSS5-Clarity/issues/20)). `Check.cmd` and `Install.cmd` now refuse a
  folder that holds no game loader itself while its `bootloader\` folder does (`xiloader.exe`, `horizon-loader.exe`,
  `phoenix-loader.exe` or `pol.exe`), before anything is written, and name the folder to extract into. Nothing is moved
  for you. If you installed into the Ashita root before, those files do nothing in game; see
  [Reporting a problem](README.md#reporting-a-problem) if you want help removing them.
- **1.3.2** (installer, tests and README; same binaries and settings as 1.3.1): **fixes crashes in crowded zones.**
  Found on HorizonXI with an RTX 5070 Ti on 2026-10-24: the game closed after anything from under a minute to an hour
  where many players stood around, with `ffximain.dll` and fault offset `0x00043ee6` in `crashes.txt`.
  - dgVoodoo gives the game an emulated graphics card whose memory is the `VRAM` setting in `dgVoodoo.conf`, and
    256 MB when that setting is missing. The `dgVoodoo.conf` that Clarity wrote for a folder without one (every
    version up to 1.3.1) had no `VRAM` line. The 4096x4096 3D buffer Clarity needs takes about half of 256 MB;
    with many characters nearby, creating one more vertex buffer fails, FFXI does not check that and crashes.
  - The installer now writes `VRAM=2048`, and raises a missing or smaller value below 1 GB to 2048 (backed up,
    restorable). A `VRAM` of 1 GB or more is kept. `Check.cmd` says what it found.
  - A launcher's own install folder (HorizonXI's `HorizonXI_Launcher`, or any launcher with `Update.exe` and
    `app-*` folders) is refused: the game never starts from there, so an install there changed nothing in game.
- **1.3.1** (installer, tests and README; same binaries and settings as 1.3.0): **retail PlayOnline / Steam.**
  Started from PlayOnline or Steam without a loader, retail either crashed right after "Play Online" or ran
  without ReShade. Found on Steam retail on 2026-10-22, and played there after the fix:
  - The game loads Direct3D 8 from the `FINAL FANTASY XI` folder, not from beside `pol.exe`, so with dgVoodoo
    only beside `pol.exe` it ran on Windows' own Direct3D 8, which ReShade never sees. The installer now
    recognises the PlayOnline folder and also puts `d3d8.dll` and `dgVoodoo.conf` in the game folder (backed up,
    restorable).
  - A leftover dgVoodoo `DDraw.dll` / `D3DImm.dll` beside `pol.exe` put ReShade into the PlayOnline menus. When
    PlayOnline hands over to the game, ReShade unloads its add-ons, the Shader Toggler does not unregister, and
    `pol.exe` crashes in `ntdll.dll` (`0xc0000005`). Refused now, as are other graphics wrappers in the game folder.
  - The depth filter follows the background resolution in the registry, which the current FINAL FANTASY XI
    Config tool rewrites on every save.
  - An older VORT already in `reshade-shaders\` is used as it is; adding Clarity's VORT beside it made both
    fail with `X3067 ambiguous function` errors.
- **1.3.0** (dgVoodoo update; installer, tests and README): **fixes the crash on launch on RTX 50 PCs**
  ([#11](https://github.com/OpMoonRise2/FFXI-DLSS5-Clarity/issues/11),
  [#12](https://github.com/OpMoonRise2/FFXI-DLSS5-Clarity/issues/12)). 1.2.x shipped dgVoodoo 2.87.2, which
  crashes with an access violation at `d3d8.dll+0xa33cc` while FFXI creates its device, seen on an RTX 5060
  and an RTX 5090, each with a second graphics adapter. dgVoodoo 2.87.5 runs on the same PC. Both builds say
  4.8.2.134, so on Phoenix the installer also replaced the launcher's working 2.87.5 with 2.87.2. 1.3.0 ships
  2.87.5 (pinned in `tools\known-good.json`) and replaces 2.87.2 with its own message. Played on 2026-10-22
  (Windower 4, RTX 4060, 2560x1440): Shader Toggler hashes, UI masking and depth unchanged. Everything else is
  as in 1.2.9.
- **1.2.9** (installer, tests and README; same binaries and settings as 1.2.8): **retail Windower.** 1.2.8 only
  recognised Windower profiles that start a loader from the bootloader folder, so a retail profile (which
  starts `pol.exe`) was refused ([#10](https://github.com/OpMoonRise2/FFXI-DLSS5-Clarity/issues/10)).
  Profiles are now resolved the way the Windower launcher does it (the path as given, then beside Windower,
  then PlayOnline's install folder from the registry), so a package in the PlayOnline folder with
  `-Windower <folder>` gets the same supersampling, bump mapping and depth filter. The refusal now names what
  each profile starts and where to install instead.
- **1.2.8** (installer, support tools and README; same binaries and settings as 1.2.7): **Windower 4 support.**
  Under Windower the effects started inside the 3D scene, so characters blinked and lost shading, nameplates
  and tunnel shadows moved with draw order, and the DLSS feed rebuilt every few seconds. The cause: Windower
  sets FFXI's background resolution to window size x supersampling, 1.0 by default, so it equals the screen
  (Ashita's 4096x4096 does not). `Install.cmd` now finds Windower (or takes `-Windower <folder>`), sets
  supersampling 1.6 and bump mapping in the profile that starts this folder's loader, and sets the depth
  filter to the resulting 3D size (4096x2304 at 2560x1440). `Restore.cmd` puts those values back.
  `CollectLogs.cmd` adds Windower's `settings.xml`, with launch argument values (logins) redacted. Played on
  2026-10-22 (Windower 4, LSB, RTX 4060, 2560x1440): UI clean, zones load normally, the feed built once in
  17 minutes of play, and Generic Depth picked the 4096x2304 buffer by itself.
- **1.2.7** (documentation only; same binaries, installer and settings as 1.2.6): adds `DISCLAIMER.md`
  (as-is, assumption of risk, limitation of liability, no affiliation) to the package and a use-at-your-own-risk
  notice at the top of the README.
- **1.2.6** (installer and support tools; same binaries and settings as 1.2.5): 1.2.5's check for NVIDIA's
  original `nvngx_dlssnr.dll` could be skipped. When `Check.cmd` / `Install.cmd` were started from PowerShell 7 (or a
  tool that passes on its environment), Windows PowerShell could not load the signature check and treated the
  file as unknown, so the RTX 50-only build was installed. The module is now loaded explicitly; `CollectLogs.cmd`
  likewise. `Test.cmd` now prints the self-test result (it only went to the helper log).
- **1.2.5** (installer and support tools; same binaries and settings as 1.2.4): stops the "DLAA only on RTX
  20/30/40" trap. Both `nvngx_dlssnr.dll` builds say 310.8.0, but NVIDIA's original runs the neural pass on RTX 50
  only.
  - `Check.cmd` and `Install.cmd` tell the builds apart (by hash, else by NVIDIA's signature) and refuse the
    original build on a confirmed RTX 20/30/40, naming the card and the fix (`-AllowDlaaOnly` overrides).
  - A DLL you put in `Dependencies\` now replaces a different copy in `host64\` (backed up). Before, `host64\`
    always won and a corrected file was silently ignored.
  - New `Test.cmd` runs the helper's self-test, which double-clicking the helper cannot do.
  - `CollectLogs.cmd` records both NVIDIA DLLs' version, hash and signature status.
  - README: which `nvngx_dlssnr.dll` to get, how to save 2 neural passes, and a Troubleshooting entry for
    `FAIL_FeatureNotSupported`.
- **1.2.4** (installer only; same binaries and settings as 1.2.3): `Check.cmd` and `Install.cmd` refuse a PC
  without an NVIDIA RTX card and name the card they found, instead of installing something that cannot run.
  Any RTX adapter passes (laptops also list their Intel/AMD graphics). If Windows cannot report the card, it
  warns and continues. `Restore.cmd` is not affected.
- **1.2.3** (support tools only; same binaries, settings and installer behaviour as 1.2.2):
  `CollectLogs.cmd` saves one zip with every log, config, the installed-file list with versions, `Check.cmd`'s
  output, GPU/driver and recent crash records (Windows user and PC names removed), so a problem report needs one
  attachment. GitHub issue form, and a crash-on-launch entry in Troubleshooting.
- **1.2.2** (installer only; same binaries and settings as 1.2.1): no more dead end for setups coming from
  another mod or launcher. 1.2.1 refused any other dgVoodoo or ReShade build with `Existing d3d8.dll differs from
  the tested stack ... requires wrapper integration`, which told users nothing they could act on. Now another
  build of the same wrapper is backed up and replaced (Restore.cmd puts it back), a text `dgVoodoo.conf` on D3D12
  or another output API is switched to D3D11 FL11, and every remaining refusal names the file and the fix (move
  the other wrapper or `host64\deep-fried-chicken*.addon64` aside, run Check.cmd again). New installer tests.
- **1.2.1** (release candidate; installer and helper verified in isolated installs, not yet played on): fixes two
  1.2.0 release defects. (1) On a fresh install the helper `host64\dlss5-feed-host64.exe` ran **without
  ReShade**: OptiScaler's GPU enumeration pinned Windows' `dxgi.dll` into the process before the helper loaded
  its own, so there was no overlay and no **Ctrl+F9** panel in the game (the helper log said `dxgi.dll here is
  Windows' own`). The played-on rig escaped this only because its extra `host64\OptiScaler\` libraries slowed
  OptiScaler's start by about 100 ms. The fork now loads the `dxgi.dll` beside the executable first (fork tag
  `v1.2.1-ffxi`; new `host64\winmm.dll`, which also ships the **Ctrl+Shift+F3-F6** neural off / style hotkeys
  the played-on rig already had). (2) The installer refused a working setup whose `reshade-shaders\` held the
  feeder effect but not VORT, with 21 `Existing shader differs or is incomplete` lines; it refused the very
  setup this package was tuned on. Now only the feeder effect must match (one from another Feeder release is
  replaced and backed up), VORT is added from `ffxi-clarity-shaders\`, and a stale `ffxi-clarity-shaders\`
  copy is refreshed. Also: `ReShade.ini` gets `RESHADE_DEPTH_INPUT_IS_REVERSED=0` when the orientation was
  never set; the shipped `OptiScaler.ini` is the 2026-10-02 reset default (working scale 0.86, FPS readout on);
  new Troubleshooting section; installer tests for the compatible-existing, stale-effect, explicit-depth and
  refusal cases. Settings access: Insert now opens OptiScaler in the helper alongside the configured key (F6),
  matching what the helper itself tells users; the helper's title bar names the real key; `cast_key=0` in an
  existing `dlss5-feed.cfg` (Ctrl+F9 off) is set back to Ctrl+F9; new Shortcuts table. Played on 2026-10-17
  (Ashita, LSB, RTX 4060, 616.56): ReShade in both processes, DLSS 310.9.1, depth reversed=0, ~29 fps.
- **1.2.0** (played on 2026-10-02: RTX 4060, driver 616.56, Phoenix and Ashita): DLSS5-Feeder **1.17.0**
  (protocol v11). `dlss5-feed.addon32`, `host64\dlss5-feed-host64.exe` and `DLSS5_Feed.fx` must come from
  the same Feeder release; `tools\known-good.json` now pins all three. Same OptiScaler fork DLL and neural
  forwarder as 1.1.1. New tested tuning: `OptiScaler.ini` DLSS-NR preset 1, Style 2 (Cinematic), intensity
  1.30, working scale 0.93, pass taper 0.16; `dlss5-feed.cfg` async home, work upscale, sharpness 0.49 and
  output hold 0.182/0.040, which the installer now forces in place of the 1.1.1 values. New
  `presets\Clarity-Lumenite-QuantMotion.ini`. Release zips now carry every licence notice their files need
  (VORT, and MinHook, Dear ImGui and dlss5-bridge inside the Feeder binaries) and no longer ship the unused
  `ReShadeUI.fxh`. `Build-Release.ps1` takes the feeder effect and VORT from whichever shader folder has
  them. Phoenix launcher notes (D3D11, MSAA off).
- **1.1.1**: fixes regressions in 1.1.0. Ships the tested neural forwarder (`nvngx.dll_dlssnr.dll`,
  the one every tested setup used) instead of a fresh build that made extra passes crush detail. A fresh
  install now gets the full tested `OptiScaler.ini` (F6 menu key, pass and taper tuning) and the helper's
  `ReShade.ini`, instead of a minimal stub. `dlss5-feed.cfg` is written one key per line with a final
  newline, so `host_window=1` can no longer end up glued to the previous line (hidden helper window).
  Existing files are still kept, never replaced.
- **1.1.0**: first release.
