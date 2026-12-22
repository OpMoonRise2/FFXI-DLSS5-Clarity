# Technical notes

How Clarity works, for people who want the details. To install and play, you only need the [README](README.md).

## How it works

FFXI is a 2002 32-bit Direct3D 8 game with no DLSS of its own. This package wires together
existing community work (credited in [CREDITS.md](CREDITS.md)) and adds a patched OptiScaler build
that fixes the problems we hit on FFXI:

| Problem | Fix (in the [OptiScaler_DLSSNR `ffxi-clarity` fork](https://github.com/OpMoonRise2/OptiScaler_DLSSNR/tree/v1.2.1-ffxi)) |
|---|---|
| Everything smears while the camera moves | **Prevent DLAA motion smearing**: DLAA's history is reset every frame while neural rendering keeps its own |
| One neural pass is too subtle | **Neural passes 1-3**, each pass with its own history, refining the previous pass's result |
| Extra passes crush dark detail to black | **Extra-pass taper**: passes 2-3 run local structure/tone at a fraction of pass 1 |
| Switching pass count means opening a menu | **Ctrl+Shift+F1 / Ctrl+Shift+F2** for 1 or 2 passes, while the game has focus |
| Comparing neural off/on and styles means opening a menu | **Ctrl+Shift+F3** neural pass off (DLAA stays); **Ctrl+Shift+F4 / F5 / F6** neural on with Default / Natural / Cinematic |
| On a fresh install the helper window had no ReShade, so no **Ctrl+F9** panel in the game | **ReShade-first dxgi load**: OptiScaler loads the `dxgi.dll` beside the helper before Windows' own, every launch, not only when the helper wins a start-up race |

**FFXI only.** Every part is set up for FFXI: dgVoodoo's Direct3D 8 path, the depth filter (FFXI draws its
3D scene into a background buffer larger than the screen), the Shader Toggler's shader list (FFXI's UI shaders, which keep
the effects off the UI) and the fork's FFXI history fixes. On other games none of that applies, and
dgVoodoo's licence only allows shipping it with a mod for a particular game. For other games use
[DLSS5-Feeder](https://github.com/jlrouzies-fr/DLSS5-Feeder) directly.

## What the installer changes

It works only inside the bootloader folder it is pointed at (by default, the bootloader the package folder sits in),
plus `d3d8.dll` and `dgVoodoo.conf` in the `FINAL FANTASY XI` folder on retail and VanaCore.

- **Wrappers: installed if missing, kept if identical, replaced if another build:** `d3d8.dll` (dgVoodoo 2.87.5;
  2.87.2, which 1.2.x shipped, is replaced), `dxgi.dll` and `host64\dxgi.dll` (ReShade, the stock build on every launcher). Another dgVoodoo or ReShade
  build (from a launcher or another mod such as Deep Fried Chicken) is backed up and replaced by the tested one.
  A file that is some other wrapper is never overwritten: `Check.cmd` says which file to move aside.
- **Added, or replaced when different:** `dlss5-feed.addon32`, `ReshadeEffectShaderToggler.addon32` and
  `.ini`, `FFXI-Clarity.ini`, `presets\`, `ffxi-clarity-shaders\`, `host64\dlss5-feed-host64.exe`,
  `host64\winmm.dll` (the patched OptiScaler), `host64\nvngx.dll_dlssnr.dll`, the two NVIDIA DLLs from
  `Dependencies\` when `host64\` has none or a different copy (that one is backed up), and `reshade-shaders\Shaders\DLSS5_Feed.fx` when an existing one is
  from another Feeder release (the effect must match the shipped add-on). An existing `reshade-shaders\` that
  already holds the feeder effect stays your effect root; nothing else is required inside it.
- **Settings it writes:**
  - `dlss5-feed.cfg`: forces `enabled`, `mode`, `reset_every`, `async_home`, `hold_strength`, `mv_scale_x/y`,
    `work_resolution` and `work_upscale` to the tested values, and adds the other tested keys only if missing.
    `cast_key=0` (Ctrl+F9 switched off) is set back to Ctrl+F9; a different key you chose is kept.
  - `host64\OptiScaler.ini`: the tested file if you have none. An existing one keeps your values; only
    `ResetDlaaHistory=true` and DLSS-NR `Enabled=true` are set in it.
  - `host64\ReShade.ini`: only if missing.
  - `ReShade.ini`: adds the `ffxi-clarity-shaders` search paths (only its VORT folder when your
    `reshade-shaders\` already holds the feeder effect, so ReShade never sees two `DLSS5_Feed.fx`, and only its
    textures when VORT is there too, so ReShade never sees two VORTs), the depth
    filter unless you already set one, and `RESHADE_DEPTH_INPUT_IS_REVERSED=0` (with upside-down and
    logarithmic at 0) unless the orientation is already decided there: FFXI's depth is not reversed, and
    ReShade assumes reversed when nothing says otherwise. If there is none, it writes a minimal one (F5
    overlay, preset `FFXI-Clarity.ini`).
  - `dgVoodoo.conf`: written if missing (Direct3D 11, `VRAM=2048`, no watermark); an existing one set to another
    output API (for example D3D12) gets `OutputAPI = d3d11_fl11_0`, and one with no `VRAM` or less than 1 GB gets
    `VRAM=2048`. Everything else is kept, and so is a `VRAM` of 1 GB or more.
- **Backups:** every file it replaces goes to `FFXI-Clarity-backup-<id>\` with a receipt. `Restore.cmd` puts
  them back and moves the files it added aside; it stops if anything changed since the install.
- **It refuses, and writes nothing,** when Windows reports no NVIDIA RTX card, FFXI or the helper is running, `d3d8.dll` / `dxgi.dll` belong to
  another wrapper (not dgVoodoo / ReShade), `dgVoodoo.conf` is in dgVoodoo's binary format, another neural
  consumer (RenoDX, Deep Fried Chicken) is in `host64\`, the NVIDIA DLLs are missing, the folder is a launcher's
  own install folder rather than the game's bootloader (for example `HorizonXI_Launcher`), or a package file fails
  its hash check. Each `NEEDED:` line in `Check.cmd` names the file and what to do.
- **Windower 4 only:** the profile values in [Windower 4](#windower-4-in-detail), in Windower's `settings.xml`. Profiles
  named in `-OffProfile` are left alone and get a `Start <profile> - Clarity off.cmd` in `FFXI-Clarity-multibox\`
  (see [Multiboxing](#multiboxing-from-the-command-line)).
- **Always added:** `FFXI-Clarity-multibox\` (`Run-ClarityOff.cmd` and the empty `off\` ReShade
  folder). They do nothing until you start a window with them.
- **Retail PlayOnline only:** `d3d8.dll` and `dgVoodoo.conf` in the `FINAL FANTASY XI` folder too (backed up
  under `game\` in the backup folder), and the depth filter from the registry's background resolution. It
  refuses a DirectDraw wrapper beside `pol.exe` and other graphics wrappers in the game folder. See
  [Retail](#retail-in-detail).
- **It never** downloads anything, touches drivers or the registry, changes launcher settings other than
  Windower's (above), or installs LumeniteFX or Zenteon shaders.

## Settings files

The Ctrl+Shift keys are not saved: the next start uses `host64\OptiScaler.ini` again. To start with 2 neural
passes every time, set them in OptiScaler's DLSS-NR section and press **Save INI**, or, with the game closed, set
`Passes = 2` under `[DlssNr]` in `host64\OptiScaler.ini` (the shipped `auto` means 1). The helper's title bar
names the menu key in use (for example "press F6/Insert HERE for OptiScaler's menu | in game: Ctrl+F9 shows this window").

Options: `Setup.ps1 -Action Install -Target "D:\Games\Ashita\bootloader" -DepthFilter 2048`.

**Phoenix launcher:** it manages the renderer itself. On every launch it re-stages its own dgVoodoo and
regenerates `bootloader\dgVoodoo.conf` from its settings, so hand edits to that file never last. Before
installing, set its graphics output to **D3D11** (the installer refuses D3D12) and **MSAA Off**, and keep
MSAA off: with MSAA on, the Shader Toggler can no longer keep the effects off the game's UI.

## Retail in detail

Retail works when started straight from PlayOnline or Steam (played on Steam retail, 2026-10-22). Square Enix's
terms for the official servers prohibit third-party tools that modify the client: see the notice at the top.

1. Close FFXI and PlayOnline. Extract the package into the PlayOnline folder that holds `pol.exe`, for example
   `C:\Program Files (x86)\PlayOnline\SquareEnix\PlayOnlineViewer\FFXI-DLSS5-Clarity-1.3.7\` or, on Steam,
   `...\steamapps\common\FFXINA\SquareEnix\PlayOnlineViewer\FFXI-DLSS5-Clarity-1.3.7\`.
2. Run `Check.cmd`, then `Install.cmd`, as in [Install](README.md#install). It recognises the PlayOnline folder (from
   the registry, or the `FINAL FANTASY XI` folder beside it) and says so.

What is different from a loader install:

- **Two folders.** PlayOnline runs the game inside `pol.exe`, but the game loads Direct3D 8 from the
  `FINAL FANTASY XI` folder, not from beside `pol.exe`. The installer also puts dgVoodoo's `d3d8.dll` and the
  same `dgVoodoo.conf` there (backed up; `Restore.cmd` takes them out again). ReShade, the add-ons and
  `host64\` stay beside `pol.exe`. Without the copy in the game folder the game runs on Windows' own
  Direct3D 8 and ReShade never sees it.
- **No ReShade in the PlayOnline menus.** A DirectDraw wrapper beside `pol.exe` (dgVoodoo's `DDraw.dll` and
  `D3DImm.dll`, often left over from another mod) puts ReShade into the PlayOnline menus, and `pol.exe` then
  crashes when PlayOnline starts FFXI. `Check.cmd` refuses it: move those two files out. ReShade and the
  "DLSS 5 Feed host" window then appear when the game window opens, not before.
- **Nothing else in the game folder.** Another graphics mod's `d3d9.dll` (DXVK), `dxgi.dll` (ReShade),
  `version.dll` (DLSS Enabler), `d3d11.dll` or `dinput8.dll` in `FINAL FANTASY XI` is refused: move it out.
- **Depth filter from the registry.** The depth filter is set to FFXI's background resolution in the registry
  (4096x4096 played on). The current FINAL FANTASY XI Config tool writes that value from its own graphics
  settings every time you save (often 3840x2160 or 4096x2304), so run `Install.cmd` again after changing
  settings there. The background must be larger than the window, see
  [Why the background resolution matters](#why-the-background-resolution-matters). To set 4096x4096 yourself,
  close the Config tool and run in an administrator command prompt:
  ```
  reg add "HKLM\SOFTWARE\WOW6432Node\PlayOnlineUS\SquareEnix\FinalFantasyXI" /v 0003 /t REG_DWORD /d 4096 /f
  reg add "HKLM\SOFTWARE\WOW6432Node\PlayOnlineUS\SquareEnix\FinalFantasyXI" /v 0004 /t REG_DWORD /d 4096 /f
  ```
  (`PlayOnlineEU` / `PlayOnline` on European and Japanese clients.) `-DepthFilter <size>` overrides it.

Windower on retail: see [Windower 4](#windower-4-in-detail); the game-folder copy above is made there too.

## VanaCore in detail

ReShade and `host64\` go beside `VanaCore.exe`; dgVoodoo's `d3d8.dll` and `dgVoodoo.conf` go into the
`FINAL FANTASY XI` folder the profile uses, because the game looks for `d3d8.dll` there. Other launchers that use that
same folder get dgVoodoo too. **Before you go back to DirectX 12, undo the install** (Clarity Setup, **Options >
Restore**, or `Restore.cmd`). There is no Clarity OFF shortcut for VanaCore.

## Windower 4 in detail

Windower 4 works on private servers and on retail. Close the Windower launcher and the game first.

- **Every install** puts a **Clarity <profile> - ON** shortcut on your desktop. Always start your main from it.
- **Private server:** extract the package into the folder holding the loader your Windower profile starts
  (the profile's executable is, for example, `bootloader\xiloader.exe`). When that folder sits inside the
  Windower folder it is found by itself: run `Check.cmd` and `Install.cmd` as usual. Otherwise pass Windower's
  folder: `Install.cmd -Windower "D:\Games\Windower4"`.
- **Retail:** your profile starts `pol.exe`, so extract the package into the PlayOnline folder that holds it
  (for example `C:\Program Files (x86)\PlayOnline\SquareEnix\PlayOnlineViewer\FFXI-DLSS5-Clarity-1.3.7\`)
  and pass Windower's folder: `Check.cmd -Windower "C:\Windower4"`, then `Install.cmd -Windower "C:\Windower4"`.
  The installer finds `pol.exe` the way Windower does (beside Windower, then PlayOnline's install folder).

For the profile that starts the game from this folder, the installer sets these in Windower's `settings.xml`.
The Windower launcher writes them to the registry on every start, so they last:

| Setting | Value | Why |
|---|---|---|
| `supersampling` | **1.6** (one you set above 1 is kept; `-SuperSampling 2.0` picks another) | Windower's background (3D) resolution is window size x supersampling. At 1.0 it equals the screen, see below |
| `width` / `height` | your window resolution, from the registry if the profile has none | without them Windower cannot work out the 3D size |
| `bumpmapping` | **true** | the setting the Shader Toggler list was taken on (Ashita, bump mapping on) |

`ReShade.ini`'s depth filter is set to that 3D size, for example **4096x2304** at 2560x1440 (**3072x1728** at
1920x1080). It is not square on Windower, so `-DepthFilter` is not used there. If you later change the window
resolution or supersampling in the Windower launcher, run `Install.cmd` again so the depth filter follows.
**Do not set supersampling back to 1** in the Windower launcher: the blinking comes back.

`Restore.cmd` puts those `settings.xml` values back, except any you changed in the launcher since (it says so).
The original `settings.xml` is also kept in the backup folder as `windower-settings.xml`.

**Keys on Windower:** start your main from the **Clarity <profile> - ON** desktop shortcut that Clarity Setup
and `Install.cmd` make (Options > Shortcuts in Clarity Setup makes it again). It asks for administrator rights like Windower does, then starts Windower
with `RESHADE_DISABLE_INPUT_HOOK=1`, a switch built into the stock ReShade: ReShade leaves the window's keyboard and
mouse alone. Without it, Windower's console text also landed in the game's chat line and Windower binds leaked to the
game (a Ctrl+Space bind opened chat): Windower keeps FFXI's own keyboard hook out of the game by checking who calls
`SetWindowsHookEx`, ReShade hooks that function in front of Windower, and FFXI's hook went in. In that window
Ctrl+F9 and Ctrl+Shift+F3-F6 still work (Clarity reads them itself); the game's ReShade overlay (F5) does not take
input. To change overlay settings, start Windower the usual way once, then go back to the shortcut.
1.3.4 and 1.3.5 used a modified ReShade build for this instead. Windows Defender flagged it, so it is withdrawn:
Install replaces it with the stock build and keeps no copy of it in the backup.

Known limits on Windower, the same as on Ashita: nameplates get the effects (FFXI draws them with the
world's shaders), and some shadows flicker slightly.

## Why the background resolution matters

The Shader Toggler starts the effects on the first draw whose render target is the size of the screen. When
FFXI's 3D background resolution is different from the screen, the 3D scene is drawn into its own buffer and
the first screen-sized draw is the scale-down of the finished scene, after all the 3D and before the UI:
one clean point every frame. When the two sizes are equal (Windower's default, supersampling 1.0), the 3D
draws themselves are screen-sized. The effects then start somewhere inside the scene, at a point that moves
with draw order. Characters and NPC body parts blink and lose shading, shadows in tunnels shake, nameplates
move with the camera, zones load in dark, and the DLSS feed rebuilds every few seconds, which wipes its
history. Picking other shader hashes only moves the problem.

## Multiboxing from the command line

With several characters on one PC, every game window starts from the same `pol.exe` or loader folder, so they
all load Clarity. To keep it on your main window and off on the others, start the other windows through
`FFXI-Clarity-multibox\Run-ClarityOff.cmd` (installed beside `pol.exe` / your loader). A window started that way
runs with no ReShade effects, no ReShade add-ons and no "DLSS 5 Feed host" helper, so it costs almost nothing
beyond the game itself. Windows started the usual way keep Clarity on. Nothing on disk is switched: closing
that window ends it.

**Windower 4.** Give your main and alt characters their own Windower profiles (for example `Main` at 2560x1440
and `Alts` at 1280x720), then name the alt profiles when you install:

```
Install.cmd -Windower "C:\Windower4" -OffProfile "Alts"
```

(Several profiles: `-OffProfile "Alts,Mule"`.) The installer then:

- puts **Clarity Main - ON** and **Clarity Alts - OFF** on your desktop, the same two shortcuts Clarity Setup
  makes. Always start your main with the first and every extra account with the second.
- also writes `FFXI-Clarity-multibox\Start Alts - Clarity off.cmd`, which does the same as the OFF shortcut.
- leaves the `Alts` profile out of the Windower changes: its supersampling and bump mapping stay as they are, and
  its window size no longer has to give the same 3D size as the main profile's. Without `-OffProfile`, two
  profiles with different sizes in one folder are refused, because ReShade's depth filter can match only one.
  With Clarity off, the alt profile can go back to supersampling 1 in the Windower launcher.

The launcher it writes runs `Windower.exe -p="Alts"`, which starts that profile without showing the launcher.
Start the same Alts shortcut once for each secondary account. Windows may ask for administrator
access before the shortcut sets the ReShade environment for its child. Starting Alts directly
from Windower skips this step. Main keeps its settings when focus changes. The shortcut leaves
your per-character init scripts and window positions alone. This is a launch-time choice.
Existing windows must be relaunched for a new profile selection to take effect.

To verify isolation, check for exactly one feed host owned by Main and the alt logs
in the off folder. A softer picture on its own cannot confirm the helper stayed off.

**Other launchers (Ashita, xiloader, PlayOnline).** Put `Run-ClarityOff.cmd` in front of the command that
starts the window, for example in a shortcut (for Windower use the `Start <profile> - Clarity off.cmd` above:
Windower runs as administrator, and Windows drops the off setting at the administrator prompt, so
`Run-ClarityOff.cmd` refuses `Windower.exe` unless it already runs as administrator):

```
"C:\Ashita\bootloader\FFXI-Clarity-multibox\Run-ClarityOff.cmd" "C:\Ashita\Ashita-cli.exe" alt.ini
```

How it works: ReShade (`dxgi.dll`) reads the `RESHADE_BASE_PATH_OVERRIDE` environment variable when the game
window opens. `Run-ClarityOff.cmd` sets it to `FFXI-Clarity-multibox\off\`, which holds a ReShade.ini with an
empty preset and no add-ons, and also sets `RESHADE_DISABLE_NETWORK_HOOK` (no add-ons at all) and
`RESHADE_DISABLE_INPUT_HOOK` (ReShade leaves that window's keyboard and mouse alone). The launcher hands these
to the game it starts. A `BasePath` line under `[INSTALL]` in your own `ReShade.ini` wins over the variable;
`Check.cmd` warns about one.

## Looks in detail

- `FFXI-Clarity.ini` (default): VORT motion vectors + DLSS feed only. Clean and cheap.
- `presets\Clarity-Lumenite-Strong.ini`: adds LumeniteFX lighting and Zenteon TurboGI. These
  shaders are **not included**; see [LIGHTING-EXTRAS.md](LIGHTING-EXTRAS.md).
- `presets\Clarity-Lumenite-QuantMotion.ini`: the current played-on look. LumeniteFX QuantMotion supplies
  DLSS's motion vectors (provider 4), with Lumenite AO, TRAA and SSSR. Also needs LumeniteFX. Known quirk,
  kept because it is the look that was played and recorded: Lumenite TRAA and SSSR read the `Kernel::` flow,
  normal and depth textures that only `lumenite_Kernel.fx` writes, and `Lumenite_Kernel` is not enabled in
  this preset, so TRAA reprojects with zero flow (its sharpening still applies) and SSSR traces against empty
  guides. Enable `Lumenite_Kernel` above DLSS 5 Feed if you want them fed; it costs GPU time.
- Neural style: OptiScaler (**F6** or **Insert** in the helper window) > DLSS-NR > Style: Default, Natural or
  **Cinematic** (`Style = 2` in `host64\OptiScaler.ini`; fresh installs get Cinematic; an existing ini keeps
  yours). Cinematic tones down shine and over-processing for a film-like look. Press **Save INI** in that menu
  after changing anything, or it is lost on exit. Ctrl+Shift+F4/F5/F6 switch styles for a quick comparison.

## Reading the logs

Logs: `bootloader\dlss5-feed.log` (game side), `bootloader\host64\dlss5-feed-host.log` (helper),
`bootloader\host64\OptiScaler.log` (upscaler and neural pass), `bootloader\ReShade.log` and `host64\ReShade.log`.
`CollectLogs.cmd` gathers all of them (see [Reporting a problem](README.md#reporting-a-problem)).

- **`Check.cmd` says `This needs an NVIDIA RTX graphics card`.** DLSS runs only on RTX cards, so the card it
  names cannot run this mod. `Microsoft Basic Display Adapter` means no graphics driver is installed: install
  the NVIDIA driver and run `Check.cmd` again. If you do have an RTX card and the name shown is wrong, open a
  command prompt in the package folder and run `Install.cmd -SkipGpuCheck`.
- **The game runs, DLSS works, but the neural look is missing (DLAA only).** `host64\OptiScaler.log` has
  `DLSS-NR create failed: ... create 0xBAD00001 (FAIL_FeatureNotSupported)` followed by `DLSS-NR did not run`,
  and the frame cost is a couple of milliseconds instead of ~20 ms. Before the game starts, the helper log has
  already said `feature 18 ... ADAPTER unsupported (min GPU architecture 0x1B0)`. Your `nvngx_dlssnr.dll` is
  NVIDIA's original build, which runs on RTX 50 only. On RTX 20/30/40 get the modified build (see
  [Requirements](README.md#requirements)), put it in `Dependencies\` and run `Install.cmd`: it replaces the one in
  `host64\` and backs it up. When the neural pass runs, `OptiScaler.log` has `DLSS-NR cost: ... ms` lines.
  The helper's requirements line is a hint, not proof: on the tested RTX 4060 it reads `NotImplemented`, and the
  neural pass runs. `OptiScaler.log` is what decides.
- **`Check.cmd` says `nvngx_dlssnr.dll is NVIDIA's original build`.** Same cause, caught before installing:
  replace the file as above. To install anyway for DLAA only, run `Install.cmd -AllowDlaaOnly` from a command
  prompt in the package folder.
- **The game crashes on launch, and `crashes.txt` names `d3d8.dll` with fault offset `0x000a33cc`.** That is
  dgVoodoo 2.87.2, which Clarity 1.2.0-1.2.9 shipped. It crashes while the game creates its device on some
  RTX 50 PCs, notably with a second graphics adapter. Install 1.3.0 or newer, which ships dgVoodoo 2.87.5. On
  Phoenix this also stops the installer replacing Phoenix's own 2.87.5 with the older build.
- **The game closes after playing a while, often where many players stand around, and `crashes.txt` names
  `ffximain.dll` with fault offset `0x00043ee6`.** dgVoodoo's emulated graphics card ran out of memory: FFXI could
  not create a vertex buffer and crashed when it used it. Run 1.3.2's `Install.cmd`, which sets `VRAM=2048` in
  `dgVoodoo.conf`. By hand: close the game, open `bootloader\dgVoodoo.conf` in Notepad and put `VRAM=2048` on the
  line under `[DirectX]` (or change the existing `VRAM` line). Your graphics card's own memory is not the limit.
- **`Check.cmd` says the folder is a launcher's own install folder.** You extracted the package where the launcher
  app lives (on HorizonXI, `%LOCALAPPDATA%\HorizonXI_Launcher`). The game starts from its bootloader folder: on
  HorizonXI `%LOCALAPPDATA%\HorizonXI\Game\bootloader`, the folder holding `horizon-loader.exe`. Extract it there.
- **The game crashes or closes on launch.** First run `Restore.cmd` if you need to play now: it puts your previous
  files back. Then, one at a time:
  1. Run `bootloader\host64\dlss5-feed-host64.exe --test`. Anything but `300/300 evaluates succeeded` points at
     the GPU, the driver or the two NVIDIA DLLs in `host64\`, not at the game.
  2. Look for leftovers from another graphics mod (DLSS 5 Manager, a standalone DLSS5-Feeder, Deep Fried
     Chicken, RenoDX): any `.addon32`, `.addon64` or `.asi` in `bootloader\` or `host64\` that is not in
     [What the installer changes](#what-the-installer-changes) belongs to something else. Move it out (keep it
     to switch back) and launch again. `installed-files.txt` in the `CollectLogs` zip lists every file with
     its product name.
  3. `crashes.txt` in the `CollectLogs` zip shows Windows' crash records. `Faulting module name` names the DLL
     that crashed; include it when you report the problem.
- **Retail: `pol.exe` closes right after "Play Online" / when FFXI starts** (`ntdll.dll`, `0xc0000005` in
  `crashes.txt`; `ReShade.log` ends with `Add-on "Reshade Effect Shader Toggler" was not unregistered!`).
  ReShade was running in the PlayOnline menus (a ReShade banner or the rainbow loading circle in the PlayOnline
  window) through a DirectDraw wrapper beside `pol.exe`. Move `DDraw.dll` and `D3DImm.dll` out of the PlayOnline
  folder; see [Retail](#retail-in-detail).
- **Retail: the game runs, but ReShade and the "DLSS 5 Feed host" window never appear in it.** `ReShade.log`
  shows the `FFXiClass` window but no swap chain after it. dgVoodoo's `d3d8.dll` is missing from the
  `FINAL FANTASY XI` folder (installed by 1.3.0 or older only beside `pol.exe`): run 1.3.1's `Install.cmd`.
- **Steam: `POL-1155` "Version Update Communication Error" with `R:FFXi.dll`.** Not caused by this mod: PlayOnline
  cannot replace `FFXi.dll` / `FFXiMain.dll` while updating (`*.tmp2` copies are left beside them). Steam's
  "Verify integrity of game files" puts back an older copy and does not help. Close PlayOnline, rename
  `FFXi.dll` and `FFXiMain.dll` in the `FINAL FANTASY XI` folder (for example to `.old`) and start again; the
  update then writes new ones.
- **`ReShade.log`: `error X3067: ambiguous function` in `vort_Motion.fx` / `vort_Defs.fxh`.** Two VORTs are on
  the effect search path: an older one in `reshade-shaders\` and Clarity's in `ffxi-clarity-shaders\`. Move the
  older `reshade-shaders\Shaders\vort_Motion.fx` and `Includes\vort_*.fxh` aside (1.3.1 no longer adds a second
  VORT on new installs).

- **Helper log: `WARNING: OptiScaler refused the feature-18 requirements query ... builds FSR 2.1.2 in place of
  DLSS`.** Expected with this stack, on every launch; the Feeder cannot see which upscaler ran and says so in
  the next lines. `host64\OptiScaler.log` can: `Creating DLSS upscaler feature`, `_CreateFeature result:
  NVSDK_NGX_Result_Success` and `DLSS v310.9.1 loaded` mean DLSS ran. `fsr` or `xess` there means
  `nvngx_dlss.dll` is missing from `host64\`.
- **Helper log: `neural consumer outcome: consumer did not intercept`.** Also expected: OptiScaler reaches the
  neural model through its own forwarder, where the Feeder's probe cannot see it. `OptiScaler.log` shows
  `DLSS-NR forwarder loaded`, `MULTIPASS: evaluated 1 passes successfully` and `DLSS-NR cost: ... ms`.
- **Helper log: `dxgi.dll here is Windows' own`.** 1.2.0 did this on fresh installs (see Changes). With 1.2.1's
  `winmm.dll` the helper log reads `dxgi.dll: ...\host64\dxgi.dll`, `OptiScaler.log` has `dxgi.dll loaded from
  the application folder`, and `host64\ReShade.log` exists. If not, report it with those three logs.
- **Depth looks wrong** (effects on the sky, or the `DLSS5_Feed_Debug` raw-depth view is inverted). `ReShade.ini`
  `PreprocessorDefinitions` must contain `RESHADE_DEPTH_INPUT_IS_REVERSED=0`; `DisplayDepth.fx` should show near
  objects dark. `host64\OptiScaler.ini` keeps `[InitFlags] DepthInverted = false`.
- **1.2.0 refused with `Existing shader differs or is incomplete` lines.** Fixed in 1.2.1; nothing to change.
- **1.2.1 refused with `Existing d3d8.dll differs from the tested stack`** (or `dxgi.dll`). Fixed in 1.2.2:
  another dgVoodoo / ReShade build is replaced (backed up). With 1.2.1, move that file out of `bootloader\`
  and run `Check.cmd` again; the installer then puts in the tested one.
- **Coming from Deep Fried Chicken.** Move `host64\deep-fried-chicken*.addon64` out of `host64\` (keep it to
  switch back) and run `Check.cmd`. Its dgVoodoo / ReShade files are replaced and backed up by `Install.cmd`.
- **Ctrl+F9 does nothing.** Click the game first (it is read by the game). `bootloader\dlss5-feed.log` shows
  `cast_key=` in its `config:` line; 0 means off. Re-run `Install.cmd` or set `cast_key=120` and `cast_mods=2`.
- **The OptiScaler menu does not open.** The key goes to the helper window, not the game: Alt+Tab to "DLSS 5
  Feed host" (or Ctrl+F9 in game) and press F6 or Insert. The title bar names the key.
- **Low fps right after login or zoning.** The first `600 frames:` line in `dlss5-feed.log` can read ~10 fps
  while the zone loads; check the next lines. Also check that FFXI's own background fps limit is not active
  while the game window lacks focus.
- **No neural effect after a hotkey.** Ctrl+Shift+F3 is the neural-off comparison key; Ctrl+Shift+F6 brings
  Cinematic back. Hotkey changes are not saved: the `OptiScaler.ini` values return at the next start.

## Building

- DLL: `git clone -b ffxi-clarity --recurse-submodules https://github.com/OpMoonRise2/OptiScaler_DLSSNR`,
  then build `OptiScaler.sln` Release x64 (VS 2022+/v143 or v145). Output `x64\Release\OptiScaler.dll`
  becomes `host64\winmm.dll`. The shipped `winmm.dll` is built from the source at tag `v1.2.1-ffxi` (its
  `ProductVersion` carries that commit id and the build time). The shipped `nvngx.dll_dlssnr.dll` is the unmodified
  forwarder from [Dagherbou's release `v0.2.0-patch1`](https://github.com/Dagherbou/OptiScaler_DLSSNR/releases/tag/v0.2.0-patch1).
- Release zip: `tools\Build-Release.ps1 -StackDir <working, played-on bootloader>`. It refuses to build unless
  the stack's `host64\winmm.dll`, `host64\nvngx.dll_dlssnr.dll`, Feeder pair and `DLSS5_Feed.fx` match
  `tools\known-good.json`, nothing non-redistributable slipped in, and every licence notice is present.
- Tests: `tools\Test-Installer.ps1 -Package dist\FFXI-DLSS5-Clarity-<version> -NvidiaDir <folder with the two
  NVIDIA DLLs>` installs into throwaway fake bootloaders and checks the result.
