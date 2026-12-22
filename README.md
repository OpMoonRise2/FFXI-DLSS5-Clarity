<p align="center">
  <img src="docs/images/clarity-logo.png" alt="Final Fantasy XI DLSS 5 Clarity logo" width="600">
</p>

<p align="center">
  <a href="https://www.nexusmods.com/finalfantasy11/mods/51"><img src="https://img.shields.io/badge/Nexus%20Mods-Download-d98f40?logo=nexusmods&logoColor=white" alt="Download on Nexus Mods"></a>
  <a href="https://github.com/OpMoonRise2/FFXI-DLSS5-Clarity/releases"><img src="https://img.shields.io/github/v/release/OpMoonRise2/FFXI-DLSS5-Clarity?label=GitHub%20release" alt="Latest GitHub release"></a>
</p>

# FFXI-DLSS5-Clarity

DLSS 5 for **Final Fantasy XI**.

> **Use this at your own risk.** Clarity is free, unofficial and comes with **no warranty**. The author is **not liable**
> for any damage or loss from using it. The installer backs up every file it replaces, but keep your own backups too.
> Some servers don't allow client mods, so check your server's rules first. You're responsible for your account, your
> PC and the NVIDIA files you download. By installing Clarity, you accept the terms in [DISCLAIMER.md](DISCLAIMER.md) and
> [LICENSE](LICENSE).

## Original vs DLSS 5 Clarity

The original game is on the left. Clarity is on the right.

<p align="center">
  <img src="docs/images/comparison-tarutaru-female.jpg" alt="Tarutaru female: original FFXI on the left, DLSS 5 Clarity on the right" width="100%">
</p>
<p align="center">
  <img src="docs/images/comparison-elvaan-female.jpg" alt="Elvaan female: original FFXI on the left, DLSS 5 Clarity on the right" width="49%">
  <img src="docs/images/comparison-hume-male.jpg" alt="Hume male: original FFXI on the left, DLSS 5 Clarity on the right" width="49%">
</p>

New to Clarity? Watch the [install guide on YouTube](https://www.youtube.com/watch?v=JU4_MjepznI). You can also download it from [Nexus Mods](https://www.nexusmods.com/finalfantasy11/mods/51).

## What it does

FFXI has no DLSS of its own. Clarity adds it. You get smoother edges, better lighting and more detail, and the picture
stays sharp when you move the camera.

It works with **Ashita, HorizonXI, Phoenix, Windower 4, retail (PlayOnline and Steam)** and **CatsEyeXI's VanaCore on
DirectX 8**. It's only for FFXI. For other games, use [DLSS5-Feeder](https://github.com/jlrouzies-fr/DLSS5-Feeder).

- **It's heavy.** On an RTX 4060 at 2560x1440, the game runs at about 27 to 29 fps. FFXI is capped at 30. A slower card or
  a higher resolution will run slower than that. See [Speed](#speed).
- **A second window opens beside the game.** It's called "DLSS 5 Feed host". The game is 32-bit and can't run DLSS
  itself, so this window does the work. Leave it open while you play.

## Requirements

- **An NVIDIA RTX card**, from the RTX 20 series up. GTX, AMD and Intel cards can't run DLSS. We test on an RTX 4060 8GB.
- **Two NVIDIA files.** We aren't allowed to include them, so you have to get them yourself:

| File | Version | Where to get it |
|---|---|---|
| `nvngx_dlss.dll` | 310.9.1 | Any game with DLSS, or [DLSS Swapper](https://github.com/beeradmoore/dlss-swapper) |
| `nvngx_dlssnr.dll` for **RTX 20, 30 or 40** | 310.8.0, **modified** | The [RenoDX Discord](https://discord.com/invite/renodx) |
| `nvngx_dlssnr.dll` for **RTX 50** | 310.8.0, NVIDIA's own or modified | A game with DLSS 5, or the RenoDX Discord |

**Get the right `nvngx_dlssnr.dll`.** Both versions say 310.8.0, but NVIDIA's own only works on RTX 50. The
installer checks this for you. The modified file we tested has this SHA-256:
`8270B350CD82DE5CE89806872CDD6B6A9249B80836B91BBEB3573470744CC206`

## Install

1. Close the game and your launcher.
2. Download the ZIP from the [releases page](https://github.com/OpMoonRise2/FFXI-DLSS5-Clarity/releases).
3. Right-click the ZIP, click **Properties**, tick **Unblock** and click **OK**. Then extract it anywhere, like your Desktop.
4. Run **Clarity Setup.exe**. If Windows says it protected your PC, click **More info**, then **Run anyway**. You see
   that because we haven't paid to sign the program.
5. Click how you start the game: **Retail**, **Ashita**, **Windower** or **VanaCore**.
6. If Setup shows a list, pick your main and click **Install selected**.
7. If Setup asks for the NVIDIA files, drag them in and click **Install**.
8. Start the game. On **Windower**, always start your main from the new **Clarity (your profile) - ON** shortcut on your
   desktop. On everything else, start it the way you always do.

**It worked if** the "DLSS 5 Feed host" window opens and the picture changes when you press **Ctrl+Shift+F3** (off) and
**Ctrl+Shift+F4** (on).

Before you install, check the notes for your launcher: [Ashita, HorizonXI and Phoenix](#ashita-horizonxi-and-phoenix),
[Windower 4](#windower-4), [Retail](#retail) or [VanaCore](#vanacore-catseyexi).

Don't use versions 1.3.4 or 1.3.5. Windows Defender flagged a file in them, so we took them down.

### Install without Clarity Setup

Use this for HorizonXI, Phoenix, or any launcher Setup doesn't find.

1. Extract the ZIP **into the folder that has your game's loader**: `horizon-loader.exe`, `phoenix-loader.exe`,
   `xiloader.exe` or, on retail, `pol.exe`. It's often called `bootloader`.
2. Put the two NVIDIA files in the `Dependencies` folder.
3. Run **Check.cmd**. It changes nothing and tells you if something is missing.
4. Run **Install.cmd**.

On Windower, `Install.cmd` may also need your Windower folder. See
[TECHNICAL.md](TECHNICAL.md#windower-4-in-detail).

### Remove it

1. Close the game.
2. In Clarity Setup, go to **Options > Restore**.
3. Pick the newest backup and click **Restore**. If you installed more than once, do this again for each older backup.

If you used `Install.cmd`, run **Restore.cmd** instead. It asks for the path of the `FFXI-Clarity-backup` folder, which is
next to your game's loader.

## Keys

Press these in the game:

| Key | What it does |
|---|---|
| **Ctrl+Shift+F3** | Turn DLSS 5 off, to compare |
| **Ctrl+Shift+F4** | Turn it on with the Default style |
| **Ctrl+Shift+F5** | Turn it on with the Natural style |
| **Ctrl+Shift+F6** | Turn it on with the Cinematic style |
| **Ctrl+Shift+F1** or **F2** | Use 1 pass or 2 passes. Two looks stronger and runs slower |
| **Ctrl+F9** | Show or hide the "DLSS 5 Feed host" window inside the game |
| **F5** | Open ReShade. If you already had ReShade, it keeps your old key. Doesn't work on a Windower main |

The Ctrl+Shift keys only last until you close the game. To change something for good:

1. Press **Ctrl+F9** in the game, or Alt+Tab to the "DLSS 5 Feed host" window.
2. Press **F6** or **Insert** to open the OptiScaler menu.
3. Change what you want in the **DLSS-NR** section and click **Save INI**.

## Ashita, HorizonXI and Phoenix

- **Ashita and HorizonXI:** set the game's **background resolution to 4096x4096**. It can't be the same as your window
  size, or characters will blink.
- **HorizonXI:** the right folder is `%LOCALAPPDATA%\HorizonXI\Game\bootloader`. The `HorizonXI_Launcher` folder is the
  wrong one.
- **Phoenix:** in the launcher, set the graphics output to **D3D11** and turn **MSAA off**. With MSAA on, the effects
  cover the menus.

## Windower 4

**Always start your main from the Clarity (your profile) - ON shortcut.** If you start it another way, what you type in the
Windower console also shows up in chat, and your keybinds reach the game. For example, a jump bound to Ctrl+Space
opens the chat window.

- Setup changes three things in your main's Windower profile: supersampling goes to 1.6, bump mapping goes on, and
  the window size is filled in if it was empty. Restore puts them back.
- **Don't set supersampling back to 1.** Characters will blink.
- If you change your resolution or supersampling in Windower later, install Clarity again.
- ReShade's own menu (F5) doesn't work in this window. The other keys do.

## Multiboxing

You can run Clarity on your main and keep it off on your other accounts, so they don't slow your PC down. This works with
Windower and Ashita.

1. Give your main its own profile in your launcher. Your other accounts can share one profile. You can name them
   anything. These steps use `Main` and `Alts`.
   **If a profile has a saved login, it only works for that one account.** This is common on private servers. In that case,
   make one profile for each account.
2. In Clarity Setup, install on `Main`.
3. Setup asks if you play more than one account. Click **Yes**. It puts **Clarity Alts - OFF** on your desktop.
4. Start your main. On Windower, use **Clarity Main - ON**. On Ashita, start it the way you always do.
5. Start each other account with **Clarity Alts - OFF**. Use the same shortcut once for each account. If you made a
   profile for each account, each one has its own OFF shortcut. If Windows asks for permission, click **Yes**.

**It worked if** only one "DLSS 5 Feed host" window is open.

Your scripts, addons and window positions stay the way they are. If you clicked No in step 3, make the shortcut in
**Options > Shortcuts**. If you start another account straight from Windower or Ashita, Clarity will be on for it.

To set this up without Clarity Setup, see
[TECHNICAL.md](TECHNICAL.md#multiboxing-from-the-command-line).

## Retail

Square Enix doesn't allow programs that change the game on its servers. Using Clarity there is your own risk.

- Setup finds PlayOnline and Steam installs by itself.
- **Your background resolution has to be bigger than your window.** Set it in the FINAL FANTASY XI Config program. Each time
  you save in that program, install Clarity again, because Config changes this setting.
- If you have `DDraw.dll` or `D3DImm.dll` next to `pol.exe`, move them out. They crash PlayOnline when ReShade is
  installed. The installer checks for this.

## VanaCore (CatsEyeXI)

Clarity works with VanaCore on **DirectX 8 only**. On DirectX 12, 11 and 9, VanaCore draws the game itself and Clarity
can't load. If you want to stay on DirectX 12, use VanaCore's own DLSS instead: type `/vana` in the game and open the DLSS
panel. While you're on DirectX 8, VanaCore's DirectX 12 effects are off.

1. In the CatsEyeXI launcher, set the renderer to **DirectX 8** and turn **bump mapping on**.
2. Close the game. In Clarity Setup, click **VanaCore**, pick your profile and click **Install selected**.
3. Start the game from the launcher the way you always do.

**Before you go back to DirectX 12, remove Clarity** in Setup under **Options > Restore**.

We've played this on CatsEyeXI with VanaCore 0.9.81 and an RTX 4060, but only for a short time so far. There's no Clarity
OFF shortcut for VanaCore.

## Looks

Clarity starts with the **Cinematic** style, which looks like film and tones down shine. Use the [keys](#keys) to try the
others.

There are two extra lighting presets. They need shader packs we can't include. [LIGHTING-EXTRAS.md](LIGHTING-EXTRAS.md)
tells you where to get them.

## Speed

Measured on an RTX 4060 8GB at 2560x1440. FFXI is capped at 30 fps.

| Setup | FPS |
|---|---|
| 1 pass, the way Clarity ships | about 27 to 29 |
| 1 pass, with the DLSS 5 resolution turned down to 55-71% | about 28 to 30 |
| 2 passes, 55-71% | about 22 to 24 |
| 3 passes | about 15 |

## Troubleshooting

**Setup or Check.cmd says you need an RTX card.** Clarity can't run on the card it names. If it says "Microsoft Basic Display
Adapter", install your NVIDIA driver first. If you do have an RTX card, follow
[Install without Clarity Setup](#install-without-clarity-setup), but in step 4 open a command prompt in the Clarity folder and
run `Install.cmd -SkipGpuCheck`.

**The game runs, but DLSS 5 doesn't change anything.** Press **Ctrl+Shift+F6** first, in case it's turned off. If that does
nothing and you have an RTX 20, 30 or 40 card, you probably have NVIDIA's own `nvngx_dlssnr.dll`. Get the modified one from
[Requirements](#requirements) and install again.

**The game crashes when it starts.**
1. To play right now, [remove Clarity](#remove-it).
2. Look for files from other graphics mods next to the game's loader, like DLSS 5 Manager, RenoDX or Deep Fried Chicken.
   Move them out.
3. Move the Clarity folder into your game folder, the one that has a `host64` folder in it. Then open the Clarity folder
   and run **Test.cmd**. It should say `300/300 evaluates succeeded`. If it doesn't, the problem is your
   driver or the two NVIDIA files.
4. Still crashing? [Report it](#reporting-a-problem).

**The game crashes in crowded places.** Install the newest version of Clarity. Versions before 1.3.2 could run out of
memory there.

**Characters blink or lose their shading.** Your background resolution is the same as your window size. On Windower, set
supersampling to 1.6. On everything else, raise the background resolution. Then install Clarity again.

**The "DLSS 5 Feed host" window doesn't open.** Clarity didn't load. Check that you installed on the profile you're playing,
and that you didn't start the game from an OFF shortcut.

**Windower console text shows up in chat.** Start your main from the **Clarity (your profile) - ON** shortcut.

**Ctrl+F9 does nothing.** Click inside the game first, then press it.

**F6 or Insert does nothing.** They only work in the "DLSS 5 Feed host" window. Press **Ctrl+F9** first.

**FPS is very low right after you log in or change zones.** That's normal while the zone loads. If it stays low, click inside
the game. Some setups slow the game down when another window is in front.

**Steam says POL-1155.** Clarity doesn't cause this one. Close PlayOnline, go to your `FINAL FANTASY XI` folder, rename
`FFXi.dll` to `FFXi.old` and `FFXiMain.dll` to `FFXiMain.old`, then start again so PlayOnline can download new ones.

Log messages and older errors are in [TECHNICAL.md](TECHNICAL.md#reading-the-logs).

## Reporting a problem

Do this right after the problem, before you start the game again. The game clears the logs when it starts.

1. Move the Clarity folder (the one you extracted) into your game folder, the one that has a `host64` folder in it. If you
   used `Install.cmd`, it's already there.
2. Open the Clarity folder and run **CollectLogs.cmd**. It puts a ZIP on your desktop. Your Windows name, PC name and
   Windower login are taken out.
3. [Open an issue on GitHub](https://github.com/OpMoonRise2/FFXI-DLSS5-Clarity/issues/new/choose) and attach the ZIP.

Please don't report problems in video comments. We can't get your logs there.

## More

- [CHANGELOG.md](CHANGELOG.md): what changed in each version
- [TECHNICAL.md](TECHNICAL.md): how it works, every file the installer changes, and how to build it
- [CREDITS.md](CREDITS.md): the people whose work this is built on

Clarity is a free fan-made mod. It isn't connected to Square Enix, NVIDIA or any server.
