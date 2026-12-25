# Filesystem tests for installer\Setup.ps1 against throwaway fake bootloaders. No game or GPU involved.
# -OldD3d8: dgVoodoo 2.87.2's D3D8.dll (shipped by 1.2.x) for the upgrade case; skipped when not given.
param([Parameter(Mandatory)][string]$Package, [Parameter(Mandatory)][string]$NvidiaDir, [string]$OldD3d8)
$ErrorActionPreference = 'Stop'
$root = Join-Path ([IO.Path]::GetTempPath()) ('fct-' + [guid]::NewGuid().ToString('N').Substring(0, 8))   # short: fixtures nest deep and plain Windows stops at 260 characters
function Assert($c, $m) { if (!$c) { throw "FAIL: $m" }; "PASS: $m" }
function Hash($p) { (Get-FileHash -LiteralPath $p).Hash }
function Get-Process { param($Name, $ErrorAction) @() }   # fixtures only: ignore any running game
# Fixtures only: a fake graphics card (WMI, then the registry fallback), so results do not depend on this PC's GPU.
# Global: inside Setup.ps1, $script: would mean Setup.ps1's own scope.
$global:ClarityFakeGpus = @('NVIDIA GeForce RTX 4060'); $global:ClarityFakeRegistryGpus = @()
function Get-CimInstance { param($ClassName, $ErrorAction) if ($global:ClarityFakeGpus -contains 'THROW') { throw 'WMI unavailable' }; $global:ClarityFakeGpus | ForEach-Object { [pscustomobject]@{ Name = $_ } } }
function Get-ItemProperty { param($Path, $ErrorAction)
    if ($Path -like '*\InstallFolder') { if ($global:ClarityFakePolDir) { [pscustomobject]@{ '1000' = $global:ClarityFakePolDir; '0001' = $global:ClarityFakeGameDir } }; return }
    # FFXI's own key (window 0001/0002, background 0003/0004): only what a test sets, never this PC's values.
    if ($Path -like '*\FinalFantasyXI') { if ($global:ClarityFakeFfxiReg) { [pscustomobject]$global:ClarityFakeFfxiReg }; return }
    $global:ClarityFakeRegistryGpus | ForEach-Object { [pscustomobject]@{ DriverDesc = $_ } } }
# Fixtures only: the signature status of an nvngx_dlssnr.dll that is not recognised by hash (Valid = NVIDIA's original,
# HashMismatch = a modified build). THROW stands for a session where the cmdlet cannot load.
$global:ClarityFakeSignature = 'HashMismatch'
function Get-AuthenticodeSignature { param($LiteralPath, $ErrorAction) if ($global:ClarityFakeSignature -eq 'THROW') { throw 'cmdlet unavailable' }; [pscustomobject]@{ Status = $global:ClarityFakeSignature } }
function Fixture($n, [switch]$NoNvidia) {
    $p = Join-Path $root $n; New-Item -ItemType Directory (Join-Path $p 'host64') -Force | Out-Null
    [IO.File]::WriteAllText((Join-Path $p 'fixture.exe'), 'not a real exe')
    if (!$NoNvidia) { foreach ($d in 'nvngx_dlss.dll','nvngx_dlssnr.dll') { Copy-Item (Join-Path $NvidiaDir $d) (Join-Path $p "host64\$d") } }
    $p
}
# The installer itself is in the package's Files folder; $Package means that folder from here on.
$PackageRoot = $Package; $Package = Join-Path $Package 'Files'
$setup = Join-Path $Package 'Setup.ps1'

# 1. Fresh install
$f = Fixture 'fresh loader'
$out = & $setup -Action Install -Target $f
Assert (Test-Path "$f\host64\winmm.dll") 'fresh: patched DLL installed'
Assert (Test-Path "$f\host64\nvngx.dll_dlssnr.dll") 'fresh: forwarder installed from payload'
Assert (Test-Path "$f\ReshadeEffectShaderToggler.addon32") 'fresh: shader toggler installed'
Assert (Test-Path "$f\presets\Clarity-Lumenite-Strong.ini") 'fresh: lighting preset installed'
Assert ((Get-Content -Raw "$f\presets\Clarity-Lumenite-QuantMotion.ini") -match 'DLSS5_MV_PROVIDER=4') 'fresh: QuantMotion preset installed (motion provider 4)'
$ini = Get-Content -Raw "$f\host64\OptiScaler.ini"
Assert ($ini -match 'ResetDlaaHistory=true' -and $ini -match '(?m)^\[DlssNr\]') 'fresh: motion fix + neural section written'
Assert ($ini -match '(?m)^\s*ShortcutKey\s*=\s*0x75' -and $ini.Length -gt 10000) 'fresh: full tested OptiScaler.ini installed (F6 menu key)'
Assert ((Get-Content -Raw "$f\host64\ReShade.ini") -match '(?m)^KeyOverlay=36,') 'fresh: helper ReShade.ini installed with [INPUT]'
$cfg = Get-Content -Raw "$f\dlss5-feed.cfg"
Assert ($cfg -notmatch '(\r?\n){2}' -and !$cfg.StartsWith("`r`n") -and $cfg.EndsWith("`r`n")) 'fresh: cfg has no blank lines and ends with a newline'
Assert ($cfg -match '(?m)^work_sharpness=0.49\r?$' -and $cfg -match '(?m)^hold_tolerance=0.040\r?$') 'fresh: tested cfg keys written'
Assert ($cfg -match '(?m)^async_home=1\r?$' -and $cfg -match '(?m)^hold_strength=0.182\r?$' -and $cfg -match '(?m)^work_upscale=1\r?$') 'fresh: forced 1.17.0 stack keys written'
$rs = Get-Content -Raw "$f\ReShade.ini"
Assert ($rs -match '(?m)^TutorialProgress=4\r?$') 'fresh: ReShade tutorial banner off'
Assert ($rs -match 'FilterResolutionWidth=4096' -and $rs -match 'UseAspectRatioHeuristics=4') 'fresh: depth filter written'
Assert ($rs -notmatch '[A-Z]:\\') 'fresh: ReShade.ini has no absolute paths'
Assert (($out -join "`n") -match 'Optional lighting pack not installed') 'fresh: missing lighting pack reported'
Assert ((Get-Content -Raw "$f\dlss5-feed.cfg") -match '(?m)^host_window=1') 'fresh: helper window visible (host_window=1)'
Assert ((Test-Path "$f\FFXI-Clarity-multibox\Run-ClarityOff.cmd") -and (Test-Path "$f\FFXI-Clarity-multibox\off\ReShade.ini")) 'fresh: multibox launchers installed'
$bk = (Get-ChildItem $f -Directory -Filter 'FFXI-Clarity-backup-*').FullName
& $setup -Action Restore -Target $f -Backup $bk | Out-Null
Assert (!(Test-Path "$f\host64\winmm.dll")) 'fresh: restore removes added DLL'

# 2. Existing install keeps tuning, custom depth
$e = Fixture 'existing loader'
[IO.File]::WriteAllText("$e\host64\OptiScaler.ini", "[DlssNr]`r`nIntensity=1.234`r`n")
[IO.File]::WriteAllText("$e\ReShade.ini", "[GENERAL]`r`nPresetPath=.\mine.ini`r`n[DEPTH]`r`nFilterResolutionWidth=2048`r`nFilterResolutionHeight=2048`r`n")
& $setup -Action Install -Target $e | Out-Null
Assert ((Get-Content -Raw "$e\host64\OptiScaler.ini") -match 'Intensity=1.234') 'existing: tuning kept'
Assert (!(Test-Path "$e\FFXI-Clarity-backup-*\host64\ReShade.ini")) 'existing: no host ReShade.ini existed, none backed up'

# 2b. 1.1.0 regression: a cfg with no trailing newline must not glue keys together
$g = Fixture 'glued cfg'
[IO.File]::WriteAllText("$g\dlss5-feed.cfg", "enabled=1`r`nwork_upscale=0host_window=1`r`nwork_sharpness=0.40")
[IO.File]::WriteAllText("$g\host64\ReShade.ini", "[INPUT]`r`nKeyOverlay=35,0,0,0`r`n")
& $setup -Action Install -Target $g | Out-Null
$cfg = Get-Content -Raw "$g\dlss5-feed.cfg"
Assert ($cfg -match '(?m)^work_upscale=1\r?$' -and $cfg -match '(?m)^host_window=1\r?$' -and $cfg -notmatch '0host_window') 'glued cfg: every key on its own line'
Assert ($cfg -match '(?m)^work_sharpness=0.40\r?$' -and $cfg.EndsWith("`r`n")) 'glued cfg: user value kept, newline-terminated'
Assert ($cfg -match '(?m)^cast_key=120\r?$' -and $cfg -match '(?m)^cast_mods=2\r?$') 'glued cfg: Ctrl+F9 cast key added when missing'

# 2c. cast_key=0 (Ctrl+F9 switched off) is re-bound; a user's own key is kept
$k = Fixture 'cast off'
[IO.File]::WriteAllText("$k\dlss5-feed.cfg", "cast_key=0`r`ncast_mods=0`r`n")
& $setup -Action Install -Target $k | Out-Null
$cfg = Get-Content -Raw "$k\dlss5-feed.cfg"
Assert ($cfg -match '(?m)^cast_key=120\r?$' -and $cfg -match '(?m)^cast_mods=2\r?$') 'cast_key=0: re-bound to Ctrl+F9'
$k2 = Fixture 'cast custom'
[IO.File]::WriteAllText("$k2\dlss5-feed.cfg", "cast_key=119`r`ncast_mods=4`r`n")
& $setup -Action Install -Target $k2 | Out-Null
$cfg = Get-Content -Raw "$k2\dlss5-feed.cfg"
Assert ($cfg -match '(?m)^cast_key=119\r?$' -and $cfg -match '(?m)^cast_mods=4\r?$') 'custom cast key kept'
Assert ((Get-Content -Raw "$g\host64\ReShade.ini") -match 'KeyOverlay=35') 'existing helper ReShade.ini kept'
$rs = Get-Content -Raw "$e\ReShade.ini"
Assert ($rs -match '(?m)^TutorialProgress=4\r?$') 'existing: ReShade tutorial banner off'
Assert ($rs -match 'PresetPath=.\\mine.ini' -and $rs -match 'FilterResolutionWidth=2048') 'existing: preset and user depth filter kept'

# 3. Explicit -DepthFilter overrides
$d = Fixture 'depth loader'
[IO.File]::WriteAllText("$d\ReShade.ini", "[DEPTH]`r`nFilterResolutionWidth=4096`r`n")
& $setup -Action Install -Target $d -DepthFilter 2048 | Out-Null
Assert ((Get-Content -Raw "$d\ReShade.ini") -match 'FilterResolutionWidth=2048') 'explicit -DepthFilter applied'

# 4. Unknown wrapper refused, missing NVIDIA refused, nothing written
$u = Fixture 'unknown wrapper'; [IO.File]::WriteAllText("$u\d3d8.dll", 'x')
$refused = $false; try { & $setup -Action Install -Target $u | Out-Null } catch { $refused = $true }
Assert ($refused -and !(Test-Path "$u\host64\winmm.dll")) 'unknown wrapper: refused, no writes'
Assert (((& $setup -Action Check -Target $u) -join "`n") -match 'NEEDED: Existing d3d8.dll is not dgVoodoo.*Move it out') 'unknown wrapper: Check says to move it aside'

# 4b. Another dgVoodoo / ReShade build (a launcher's, Deep Fried Chicken's): replaced with a backup, Restore undoes it.
#     1.2.1 refused these with "differs from the tested stack". Same version resource, different bytes.
try {
$w = Fixture 'other wrapper builds'
foreach ($rel in 'd3d8.dll','dxgi.dll','host64\dxgi.dll') {
    $b = [IO.File]::ReadAllBytes((Join-Path $Package "payload\$rel")); [IO.File]::WriteAllBytes("$w\$rel", $b + [byte[]](1,2,3))
}
$before = Hash "$w\d3d8.dll"
$chk = (& $setup -Action Check -Target $w) -join "`n"
Assert ($chk -notmatch 'NEEDED' -and $chk -match 'd3d8.dll is dgVoodoo .*Install replaces it' -and $chk -match 'host64\\dxgi.dll is ReShade .*Install replaces it') 'other builds: preflight passes and announces the replacements'
& $setup -Action Install -Target $w | Out-Null
Assert ((Hash "$w\d3d8.dll") -eq (Hash (Join-Path $Package 'payload\d3d8.dll')) -and (Hash "$w\host64\dxgi.dll") -eq (Hash (Join-Path $Package 'payload\host64\dxgi.dll'))) 'other builds: tested wrappers installed'
$bk = (Get-ChildItem $w -Directory -Filter 'FFXI-Clarity-backup-*').FullName
Assert ((Hash "$bk\d3d8.dll") -eq $before) 'other builds: original d3d8.dll backed up'
& $setup -Action Restore -Target $w -Backup $bk | Out-Null
Assert ((Hash "$w\d3d8.dll") -eq $before) 'other builds: restore put the original d3d8.dll back'
} catch { if ("$_" -match 'virus|potentially unwanted|Windows security blocked') { 'SKIP: other wrapper builds (antivirus on this PC blocked the altered stand-in copies the test makes; nothing shipped is involved)' } else { throw } }
$n = Fixture 'no nvidia' -NoNvidia
$refused = $false; try { & $setup -Action Install -Target $n | Out-Null } catch { $refused = $true }
Assert ($refused -and !(Test-Path "$n\host64\winmm.dll")) 'missing NVIDIA DLLs: refused, no writes'

# 5. Lighting pack detection
$l = Fixture 'lighting'
New-Item -ItemType Directory "$l\reshade-shaders\Shaders\x" -Force | Out-Null
foreach ($s in 'lumenite_Kernel.fx','Zenteon_TurboGI.fx') { [IO.File]::WriteAllText("$l\reshade-shaders\Shaders\x\$s", '//') }
Assert (((& $setup -Action Check -Target $l) -join "`n") -match 'Optional lighting pack found') 'lighting pack detected on Check'

# 6. Compatible existing setup (the played-on layout): the active preset's effects live in reshade-shaders\
#    with this release's DLSS5_Feed.fx and LumeniteFX, VORT is absent there, and a stale 1.1.x copy of the
#    feeder effect sits in ffxi-clarity-shaders\. 1.2.0 refused this with 21 "differs or is incomplete" lines.
$feedFx = Join-Path $Package 'payload\ffxi-clarity-shaders\Shaders\DLSS5_Feed.fx'
$c = Fixture 'compatible existing'
New-Item -ItemType Directory "$c\reshade-shaders\Shaders","$c\reshade-shaders\Textures","$c\ffxi-clarity-shaders\Shaders" -Force | Out-Null
Copy-Item $feedFx "$c\reshade-shaders\Shaders\DLSS5_Feed.fx"
Copy-Item (Join-Path $Package 'payload\ffxi-clarity-shaders\Shaders\ReShade.fxh') "$c\reshade-shaders\Shaders\ReShade.fxh"
[IO.File]::WriteAllText("$c\reshade-shaders\Shaders\lumenite_Kernel.fx", '//')
[IO.File]::WriteAllText("$c\ffxi-clarity-shaders\Shaders\DLSS5_Feed.fx", '// stale 1.1.x feeder effect')
[IO.File]::WriteAllText("$c\ReShade.ini", "[GENERAL]`r`nEffectSearchPaths=.\reshade-shaders\Shaders\**`r`nTextureSearchPaths=.\reshade-shaders\Textures\**`r`nPreprocessorDefinitions=DLSS5_MV_PROVIDER=3`r`nPresetPath=.\ReshadePreset.ini`r`n[DEPTH]`r`nFilterResolutionWidth=4096`r`nFilterResolutionHeight=4096`r`nUseAspectRatioHeuristics=4`r`n")
$chk = (& $setup -Action Check -Target $c) -join "`n"
Assert ($chk -notmatch 'NEEDED' -and $chk -match 'stays the effect root' -and $chk -match 'no depth orientation') 'compatible: preflight passes, reports the kept effect root and the depth orientation'
& $setup -Action Install -Target $c | Out-Null
Assert ((Hash "$c\reshade-shaders\Shaders\DLSS5_Feed.fx") -eq (Hash $feedFx)) 'compatible: matching feeder effect in reshade-shaders left as is'
Assert ((Hash "$c\ffxi-clarity-shaders\Shaders\DLSS5_Feed.fx") -eq (Hash $feedFx)) 'compatible: stale ffxi-clarity-shaders copy refreshed'
Assert (Test-Path "$c\ffxi-clarity-shaders\Shaders\vort_Shaders\vort_Motion.fx") 'compatible: VORT installed into ffxi-clarity-shaders'
$rs = Get-Content -Raw "$c\ReShade.ini"
Assert ($rs.Contains('EffectSearchPaths=.\reshade-shaders\Shaders\**,.\ffxi-clarity-shaders\Shaders\vort_Shaders\**')) 'compatible: only the VORT path added to the effect search path (no second DLSS5_Feed.fx)'
Assert ($rs.Contains('TextureSearchPaths=.\reshade-shaders\Textures\**,.\ffxi-clarity-shaders\Textures\**')) 'compatible: texture path added'
Assert ($rs.Contains('PreprocessorDefinitions=DLSS5_MV_PROVIDER=3,RESHADE_DEPTH_INPUT_IS_REVERSED=0,RESHADE_DEPTH_INPUT_IS_UPSIDE_DOWN=0,RESHADE_DEPTH_INPUT_IS_LOGARITHMIC=0')) 'compatible: depth orientation added after the user''s definitions'
Assert ($rs -match 'PresetPath=.\\ReshadePreset.ini' -and $rs -match 'FilterResolutionWidth=4096') 'compatible: preset and depth filter kept'
Assert (Test-Path "$c\host64\winmm.dll") 'compatible: patched DLL installed'

# 7. Feeder effect from another release in reshade-shaders\: replaced with a backup, and Restore brings it back
$s = Fixture 'stale feeder effect'
New-Item -ItemType Directory "$s\reshade-shaders\Shaders" -Force | Out-Null
[IO.File]::WriteAllText("$s\reshade-shaders\Shaders\DLSS5_Feed.fx", '// 1.1.x feeder effect')
$chk = (& $setup -Action Check -Target $s) -join "`n"
Assert ($chk -match 'from another Feeder release: Install replaces it') 'stale feeder: preflight announces the replacement'
& $setup -Action Install -Target $s | Out-Null
Assert ((Hash "$s\reshade-shaders\Shaders\DLSS5_Feed.fx") -eq (Hash $feedFx)) 'stale feeder: replaced with the shipped effect'
$bk = (Get-ChildItem $s -Directory -Filter 'FFXI-Clarity-backup-*').FullName
Assert ((Get-Content -Raw "$bk\reshade-shaders\Shaders\DLSS5_Feed.fx") -eq '// 1.1.x feeder effect') 'stale feeder: original backed up'
& $setup -Action Restore -Target $s -Backup $bk | Out-Null
Assert ((Get-Content -Raw "$s\reshade-shaders\Shaders\DLSS5_Feed.fx") -eq '// 1.1.x feeder effect') 'stale feeder: restore put the original back'
Assert (!(Test-Path "$s\host64\winmm.dll")) 'stale feeder: restore removed the added DLL'

# 8. An explicit depth orientation (either value) is the user's decision and stays
$o = Fixture 'explicit depth'
[IO.File]::WriteAllText("$o\ReShade.ini", "[GENERAL]`r`nPreprocessorDefinitions=RESHADE_DEPTH_INPUT_IS_REVERSED=1`r`n")
& $setup -Action Install -Target $o | Out-Null
Assert ((Get-Content -Raw "$o\ReShade.ini") -match '(?m)^PreprocessorDefinitions=RESHADE_DEPTH_INPUT_IS_REVERSED=1\r?$') 'explicit depth orientation kept'

# 9. A D3D12 text dgVoodoo.conf is switched to D3D11 FL11 (backed up); a binary one and another neural consumer
#    still refuse with no writes, naming what to do.
$x = Fixture 'd3d12 dgvoodoo'; [IO.File]::WriteAllText("$x\dgVoodoo.conf", "[General]`r`nOutputAPI                            = d3d12_fl11_0`r`nFullScreenMode = false`r`n")
Assert (((& $setup -Action Check -Target $x) -join "`n") -match 'Install sets OutputAPI = d3d11_fl11_0') 'D3D12 dgVoodoo.conf: preflight announces the fix'
& $setup -Action Install -Target $x | Out-Null
$dgc = Get-Content -Raw "$x\dgVoodoo.conf"
Assert ($dgc -match '(?m)^OutputAPI\s*= d3d11_fl11_0\r?$' -and $dgc -match 'FullScreenMode = false' -and (Test-Path "$x\host64\winmm.dll")) 'D3D12 dgVoodoo.conf: set to D3D11 FL11, other keys kept, installed'
Assert ((Get-Content -Raw "$x\FFXI-Clarity-backup-*\dgVoodoo.conf") -match 'd3d12_fl11_0') 'D3D12 dgVoodoo.conf: original backed up'
$xb = Fixture 'binary dgvoodoo'; [IO.File]::WriteAllBytes("$xb\dgVoodoo.conf", [byte[]](0x44,0x47,0x56,0,1,0,0,0))
$refused = $false; try { & $setup -Action Install -Target $xb | Out-Null } catch { $refused = $true }
Assert ($refused -and !(Test-Path "$xb\host64\winmm.dll") -and !(Get-ChildItem $xb -Directory -Filter 'FFXI-Clarity-backup-*')) 'binary dgVoodoo.conf: refused, no writes'
$y = Fixture 'neural consumer'; [IO.File]::WriteAllText("$y\host64\deep-fried-chicken.addon64", 'x')
$refused = $false; try { & $setup -Action Install -Target $y | Out-Null } catch { $refused = $true }
Assert ($refused -and !(Test-Path "$y\host64\winmm.dll")) 'other neural consumer in host64: refused, no writes'
Assert (((& $setup -Action Check -Target $y) -join "`n") -match 'host64\\deep-fried-chicken.addon64 is another neural consumer.*Move it out of host64') 'other neural consumer: Check names the file to move'

# 9b. dgVoodoo's emulated card has 256 MB when VRAM is unset; with the 4096x4096 3D buffer FFXI then crashes in crowded
#     zones (ffximain.dll+0x43ee6, 2026-10-24). A missing or smaller VRAM is raised to 2048 (backed up); 1 GB and up is kept.
$vf = Fixture 'vram fresh'; & $setup -Action Install -Target $vf | Out-Null
Assert ((Get-Content -Raw "$vf\dgVoodoo.conf") -match '(?m)^VRAM=2048\r?$') 'VRAM: fresh install writes VRAM=2048'
$vm = Fixture 'vram minimal'; [IO.File]::WriteAllText("$vm\dgVoodoo.conf", "[General]`r`nOutputAPI=d3d11_fl11_0`r`nFullScreenMode=false`r`n[DirectX]`r`nResolution=unforced`r`ndgVoodooWatermark=false`r`n")
Assert (((& $setup -Action Check -Target $vm) -join "`n") -match "no VRAM setting, so dgVoodoo's default of 256 MB.*Install sets VRAM = 2048") 'VRAM: 1.3.1 minimal config (no VRAM line) announced'
& $setup -Action Install -Target $vm | Out-Null
$dgc = Get-Content -Raw "$vm\dgVoodoo.conf"
Assert ($dgc -match '(?ms)^\[DirectX\]\r?\n.*^VRAM=2048\r?$' -and $dgc -match '(?m)^OutputAPI=d3d11_fl11_0\r?$' -and $dgc -match 'dgVoodooWatermark=false') 'VRAM: missing VRAM added under [DirectX], other keys kept'
$v2 = Fixture 'vram 256'; [IO.File]::WriteAllText("$v2\dgVoodoo.conf", "[General]`r`nOutputAPI                            = d3d11_fl11_0`r`n`r`n[DirectX]`r`nVideoCard                           = internal3D`r`nVRAM                                = 256`r`nFiltering                           = appdriven`r`n")
Assert (((& $setup -Action Check -Target $v2) -join "`n") -match 'gives FFXI 256 MB of video memory.*Install sets VRAM = 2048') 'VRAM: 256 MB announced'
& $setup -Action Install -Target $v2 | Out-Null
$dgc = Get-Content -Raw "$v2\dgVoodoo.conf"
Assert ($dgc -match '(?m)^VRAM=2048\r?$' -and $dgc -notmatch '= 256' -and $dgc -match 'VideoCard\s+= internal3D' -and $dgc -match 'Filtering\s+= appdriven') 'VRAM: 256 raised to 2048 in place, other keys kept'
$bk = (Get-ChildItem $v2 -Directory -Filter 'FFXI-Clarity-backup-*').FullName
Assert ((Get-Content -Raw "$bk\dgVoodoo.conf") -match 'VRAM\s+= 256') 'VRAM: original 256 config backed up'
& $setup -Action Restore -Target $v2 -Backup $bk | Out-Null
Assert ((Get-Content -Raw "$v2\dgVoodoo.conf") -match 'VRAM\s+= 256') 'VRAM: restore puts the 256 config back'
foreach ($keep in '1GB', '4096') {
    $vk = Fixture "vram $keep"; $text = "[General]`r`nOutputAPI = d3d11_fl11_0`r`n[DirectX]`r`nVRAM                                = $keep`r`n"; [IO.File]::WriteAllText("$vk\dgVoodoo.conf", $text)
    $chk = (& $setup -Action Check -Target $vk) -join "`n"
    & $setup -Action Install -Target $vk | Out-Null
    Assert ($chk -notmatch 'video memory|Install sets VRAM' -and (Get-Content -Raw "$vk\dgVoodoo.conf") -eq $text) "VRAM: $keep kept, config untouched"
}

# 9c. A launcher's own install folder (HorizonXI_Launcher, Squirrel Update.exe + app-*) never starts the game: refused, no
#     writes. The same folder with a game loader in it, and any folder with a custom loader (fixture.exe), still installs.
$hl = Fixture 'horizon launcher'; [IO.File]::WriteAllText("$hl\HorizonXI-Launcher.exe", 'not a real exe'); [IO.File]::WriteAllText("$hl\Update.exe", 'not a real exe'); New-Item -ItemType Directory "$hl\app-2.0.3" -Force | Out-Null
$chk = (& $setup -Action Check -Target $hl) -join "`n"
Assert ($chk -match "NEEDED: .* is a launcher's own install folder.*HorizonXI\\Game\\bootloader") 'launcher folder: HorizonXI launcher refused, names the bootloader folder'
$refused = $false; try { & $setup -Action Install -Target $hl | Out-Null } catch { $refused = $true }
Assert ($refused -and !(Test-Path "$hl\host64\winmm.dll") -and !(Get-ChildItem $hl -Directory -Filter 'FFXI-Clarity-backup-*')) 'launcher folder: install refused, no writes'
$sq = Fixture 'squirrel launcher'; [IO.File]::WriteAllText("$sq\Update.exe", 'not a real exe'); New-Item -ItemType Directory "$sq\app-1.0.0" -Force | Out-Null
Assert (((& $setup -Action Check -Target $sq) -join "`n") -match "NEEDED: .* is a launcher's own install folder") 'launcher folder: other Squirrel launcher refused'
[IO.File]::WriteAllText("$hl\horizon-loader.exe", 'not a real exe')
Assert (((& $setup -Action Check -Target $hl) -join "`n") -notmatch "launcher's own install folder") 'launcher folder: with horizon-loader.exe beside it, not refused'

# 9d. An Ashita root (Ashita-cli.exe, addons\, config\, plugins\, bootloader\ holding the game loader) is not where the
#     game starts: an install there passed Check, Install and the host test and the game ran with no effect (2026-11-03,
#     #20). Refused before any write, naming the bootloader folder; Install is refused without Check having run first.
function AshitaRoot($n, $loader) {
    $p = Fixture $n; [IO.File]::WriteAllText("$p\Ashita-cli.exe", 'not a real exe'); [IO.File]::WriteAllText("$p\Ashita.dll", 'not a real dll')
    foreach ($dir in 'addons','config','plugins','scripts','bootloader') { New-Item -ItemType Directory "$p\$dir" -Force | Out-Null }
    if ($loader) { [IO.File]::WriteAllText("$p\bootloader\$loader", 'not a real exe') }
    $p
}
# Every file with its size, time and hash, and every folder by name (NTFS updates a folder's own time lazily).
function Listing($p) { (Get-ChildItem -LiteralPath $p -Recurse -Force | Sort-Object FullName | ForEach-Object { if ($_.PSIsContainer) { "D|$($_.FullName)" } else { "F|$($_.FullName)|$($_.Length)|$($_.LastWriteTimeUtc.Ticks)|$(Hash $_.FullName)" } }) -join "`n" }
$ar = AshitaRoot 'caldera root' 'xiloader.exe'; $before = Listing $ar
$refused = $false; $err = ''; try { & $setup -Action Install -Target $ar | Out-Null } catch { $refused = $true; $err = "$_" }
Assert ($refused -and $err -match 'No installation files changed') 'ashita root: Install run directly (no Check first) is refused'
Assert ((Listing $ar) -eq $before -and !(Test-Path "$ar\host64\winmm.dll") -and !(Get-ChildItem $ar -Directory -Filter 'FFXI-Clarity-backup-*')) 'ashita root: no file written, no backup folder made'
$chk = (& $setup -Action Check -Target $ar) -join "`n"
Assert ($chk -match "NEEDED: This is the Ashita / launcher root folder, not the game's bootloader folder: " + [regex]::Escape($ar) + '\.') 'ashita root: Check names the root folder'
Assert ($chk -match ('The game starts from ' + [regex]::Escape("$ar\bootloader\") + ' \(it holds xiloader\.exe\).*Extract the FFXI-DLSS5-Clarity-\S+ folder inside ' + [regex]::Escape("$ar\bootloader\"))) 'ashita root: Check names the nested bootloader and what to do'
Assert ((Listing $ar) -eq $before) 'ashita root: Check wrote nothing'
$hr = AshitaRoot 'horizon game root' 'horizon-loader.exe'
Assert (((& $setup -Action Check -Target $hr) -join "`n") -match "NEEDED: This is the Ashita / launcher root.*it holds horizon-loader\.exe") 'ashita root: HorizonXI Game folder (horizon-loader.exe in bootloader) refused too'
# The right folder: the same layout's bootloader\ installs normally.
$ab = Join-Path $ar 'bootloader'; New-Item -ItemType Directory "$ab\host64" -Force | Out-Null
foreach ($d in 'nvngx_dlss.dll','nvngx_dlssnr.dll') { Copy-Item (Join-Path $NvidiaDir $d) "$ab\host64\$d" }
$chk = (& $setup -Action Check -Target $ab) -join "`n"
Assert ($chk -notmatch 'NEEDED' -and $chk -match 'File prerequisites passed') 'ashita bootloader: Check passes'
& $setup -Action Install -Target $ab | Out-Null
Assert ((Test-Path "$ab\host64\winmm.dll") -and (Test-Path "$ab\dxgi.dll") -and @(Get-ChildItem $ab -Directory -Filter 'FFXI-Clarity-backup-*').Count -eq 1) 'ashita bootloader: installs'
# Not enough evidence, not refused: a nested bootloader\ without a known loader, and a target that holds its own loader.
$amb = AshitaRoot 'ashita root unknown loader' 'custom-loader.exe'
Assert (((& $setup -Action Check -Target $amb) -join "`n") -notmatch 'launcher root folder') 'ashita root: nested bootloader without a known loader is not refused'
$own = Fixture 'loader with nested bootloader'; [IO.File]::WriteAllText("$own\xiloader.exe", 'not a real exe'); New-Item -ItemType Directory "$own\bootloader" -Force | Out-Null; [IO.File]::WriteAllText("$own\bootloader\xiloader.exe", 'not a real exe')
Assert (((& $setup -Action Check -Target $own) -join "`n") -notmatch 'launcher root folder') 'ashita root: a target holding its own loader is not refused'
$bare = Fixture 'no bootloader folder'; [IO.File]::WriteAllText("$bare\Ashita-cli.exe", 'not a real exe')
Assert (((& $setup -Action Check -Target $bare) -join "`n") -notmatch 'launcher root folder') 'ashita root: no bootloader\ folder, not refused (unchanged behaviour)'

# 10. CollectLogs: one zip with logs, file list and Check output; user name scrubbed, binary config intact, install untouched
$cl = Fixture 'collect logs'; Copy-Item "$xb\dgVoodoo.conf" "$cl\dgVoodoo.conf"; Copy-Item "$y\host64\deep-fried-chicken.addon64" "$cl\host64\"
[IO.File]::WriteAllText("$cl\dlss5-feed.log", "host game: C:\Users\$env:USERNAME\Ashita\bootloader\xiloader.exe`r`n")
[IO.File]::WriteAllText("$cl\host64\OptiScaler.log", "DLSS v310.9.1 loaded`r`n")
$before = (Get-ChildItem $cl -Recurse -File | ForEach-Object { "$($_.FullName)|$(Hash $_.FullName)" }) -join "`n"
$clOut = Join-Path $root 'collect out'; $env:CLARITY_NO_EXPLORER = '1'
# The running game holds its logs open for writing; the collector must still read them
$held = [IO.File]::Open("$cl\host64\OptiScaler.log", 'Open', 'Write', 'Read')
try { & (Join-Path $Package 'CollectLogs.ps1') -Target $cl -OutDir $clOut | Out-Null } finally { $held.Dispose() }
Remove-Item Env:\CLARITY_NO_EXPLORER
$after = (Get-ChildItem $cl -Recurse -File | ForEach-Object { "$($_.FullName)|$(Hash $_.FullName)" }) -join "`n"
Assert ($before -eq $after) 'collect: install folder unchanged'
$zipPath = @(Get-ChildItem $clOut -Filter 'FFXI-Clarity-support-*.zip')
Assert ($zipPath.Count -eq 1) 'collect: one support zip written'
$unz = Join-Path $root 'collect unzipped'; Add-Type -AssemblyName System.IO.Compression.FileSystem
$za = [IO.Compression.ZipFile]::OpenRead($zipPath[0].FullName); $names = @($za.Entries | ForEach-Object FullName); $za.Dispose()
Assert (!($names -match '\\')) 'collect: zip paths use forward slashes'
[IO.Compression.ZipFile]::ExtractToDirectory($zipPath[0].FullName, $unz)
Assert ((Test-Path "$unz\files\host64\OptiScaler.log") -and (Test-Path "$unz\check.txt") -and (Test-Path "$unz\system.txt") -and (Test-Path "$unz\crashes.txt")) 'collect: logs (one held open for writing), Check output, system and crash records included'
$feed = Get-Content -Raw "$unz\files\dlss5-feed.log"
Assert ($feed -match 'C:\\Users\\<user>\\Ashita' -and $feed -notmatch [regex]::Escape("\$env:USERNAME\")) 'collect: Windows user name scrubbed from logs'
Assert ((Hash "$unz\files\dgVoodoo.conf") -eq (Hash "$cl\dgVoodoo.conf")) 'collect: binary dgVoodoo.conf copied byte for byte'
Assert ((Get-Content -Raw "$unz\installed-files.txt") -match 'host64\\deep-fried-chicken.addon64') 'collect: file list shows another mod in host64'
Assert ((Get-Content -Raw "$unz\check.txt") -match 'deep-fried-chicken') 'collect: Check output names the conflict'
Assert (!(Select-String -Path "$unz\*.txt","$unz\files\*.log" -Pattern ([regex]::Escape($env:COMPUTERNAME)) -Quiet)) 'collect: PC name scrubbed'
# A package extracted outside a bootloader (Downloads, Desktop) must not list that folder
$nb = Join-Path $root 'not a bootloader'; New-Item -ItemType Directory $nb | Out-Null; [IO.File]::WriteAllText("$nb\private-notes.txt", 'x')
$nbOut = Join-Path $root 'collect out nb'; $env:CLARITY_NO_EXPLORER = '1'
$nbMsg = (& (Join-Path $Package 'CollectLogs.ps1') -Target $nb -OutDir $nbOut) -join "`n"
Remove-Item Env:\CLARITY_NO_EXPLORER
$nbUnz = Join-Path $root 'collect unzipped nb'; [IO.Compression.ZipFile]::ExtractToDirectory((Get-ChildItem $nbOut -Filter '*.zip')[0].FullName, $nbUnz)
Assert ($nbMsg -match 'does not look like a bootloader' -and (Get-Content -Raw "$nbUnz\installed-files.txt") -notmatch 'private-notes' -and !(Test-Path "$nbUnz\folders.txt")) 'collect: non-bootloader folder not listed, user warned'

# 11. GPU check: any RTX adapter passes; a confirmed non-RTX card is refused with no writes; when Windows lists no
#     adapter it warns instead of blocking; -SkipGpuCheck overrides; Restore is never gated.
$gp = Fixture 'gpu check'
foreach ($g in 'NVIDIA GeForce GTX 1660 SUPER','NVIDIA GeForce MX450','AMD Radeon RX 7900 XTX','Intel(R) Arc(TM) A770 Graphics') {
    $global:ClarityFakeGpus = @($g)
    Assert (((& $setup -Action Check -Target $gp) -join "`n") -match ('NEEDED: This needs an NVIDIA RTX graphics card.*Found: ' + [regex]::Escape($g))) "non-RTX ($g): Check refuses and names the card"
}
$global:ClarityFakeGpus = @('NVIDIA GeForce GTX 1080 Ti')
$refused = $false; try { & $setup -Action Install -Target $gp | Out-Null } catch { $refused = $true }
Assert ($refused -and !(Test-Path "$gp\host64\winmm.dll") -and !(Get-ChildItem $gp -Directory -Filter 'FFXI-Clarity-backup-*')) 'non-RTX: install refused, no writes'
& $setup -Action Install -Target $gp -SkipGpuCheck | Out-Null
Assert (Test-Path "$gp\host64\winmm.dll") 'non-RTX + -SkipGpuCheck: installed'
& $setup -Action Restore -Target $gp -Backup (Get-ChildItem $gp -Directory -Filter 'FFXI-Clarity-backup-*').FullName | Out-Null
Assert (!(Test-Path "$gp\host64\winmm.dll")) 'non-RTX: Restore still works'
$global:ClarityFakeGpus = @('Microsoft Basic Display Adapter')
Assert (((& $setup -Action Check -Target $gp) -join "`n") -match 'NEEDED: This needs an NVIDIA RTX.*install the NVIDIA driver') 'no driver (Basic Display Adapter): refused with the driver hint'
foreach ($set in @(@('Intel(R) UHD Graphics','NVIDIA GeForce RTX 3050 Laptop GPU'), @('NVIDIA RTX A4000'), @('Quadro RTX 5000'), @('NVIDIA TITAN RTX'), @('NVIDIA GeForce RTX 5090','Microsoft Remote Display Adapter'))) {
    $global:ClarityFakeGpus = $set; $chk = (& $setup -Action Check -Target $gp) -join "`n"
    Assert ($chk -match 'File prerequisites passed' -and $chk -notmatch 'RTX graphics card|WARNING') "RTX ($($set -join ' + ')): passes"
}
$global:ClarityFakeGpus = @('THROW'); $global:ClarityFakeRegistryGpus = @('NVIDIA GeForce RTX 4070')
$chk = (& $setup -Action Check -Target $gp) -join "`n"
Assert ($chk -match 'File prerequisites passed' -and $chk -notmatch 'WARNING') 'WMI fails: registry fallback finds the RTX card'
$global:ClarityFakeRegistryGpus = @()
$chk = (& $setup -Action Check -Target $gp) -join "`n"
Assert ($chk -match 'WARNING: Windows did not report a graphics card' -and $chk -match 'File prerequisites passed') 'no adapter reported at all: warns, does not block'
$global:ClarityFakeGpus = @('NVIDIA GeForce RTX 4060')

# 12. nvngx_dlssnr.dll build (2026-10-19 report: an RTX 4070 Ti with NVIDIA's original 310.8.0 got DLAA only, with
#     FAIL_FeatureNotSupported in OptiScaler.log). The original runs the neural pass on RTX 50 only, so on a
#     confirmed RTX 20/30/40 it is refused unless -AllowDlaaOnly; a Dependencies\ copy replaces a different host64\ one.
#     Another build is made by appending bytes to the tested one (still a valid x64 DLL, different hash).
function OtherDlssNr($p) { Copy-Item (Join-Path $NvidiaDir 'nvngx_dlssnr.dll') $p -Force; $s = [IO.File]::Open($p, 'Append'); try { $s.Write([byte[]](7,7,7), 0, 3) } finally { $s.Dispose() } }
$global:ClarityFakeGpus = @('NVIDIA GeForce RTX 4070 Ti')
# The next two cases need the real tested nvngx_dlssnr.dll in -NvidiaDir (CI runs with stand-ins): skipped otherwise.
$haveTestedDlssNr = (Hash (Join-Path $NvidiaDir 'nvngx_dlssnr.dll')) -eq '8270B350CD82DE5CE89806872CDD6B6A9249B80836B91BBEB3573470744CC206'
if ($haveTestedDlssNr) {
    $t = Fixture 'dlssnr tested'
    $chk = (& $setup -Action Check -Target $t) -join "`n"
    Assert ($chk -match 'File prerequisites passed' -and $chk -notmatch 'nvngx_dlssnr') 'dlssnr tested build on RTX 40: passes, nothing to say'
} else { 'SKIP: dlssnr tested build on RTX 40 (-NvidiaDir has no tested nvngx_dlssnr.dll)' }
$o = Fixture 'dlssnr original'; OtherDlssNr "$o\host64\nvngx_dlssnr.dll"; $global:ClarityFakeSignature = 'Valid'
$chk = (& $setup -Action Check -Target $o) -join "`n"
Assert ($chk -match "NEEDED: host64\\nvngx_dlssnr.dll is NVIDIA's original build.*RTX 4070 Ti.*DLAA only.*Dependencies\\.*Install.cmd -AllowDlaaOnly") 'dlssnr original on RTX 40: Check refuses, names the card, the fix and the override'
$refused = $false; try { & $setup -Action Install -Target $o | Out-Null } catch { $refused = $true }
Assert ($refused -and !(Test-Path "$o\host64\winmm.dll") -and !(Get-ChildItem $o -Directory -Filter 'FFXI-Clarity-backup-*')) 'dlssnr original on RTX 40: install refused, no writes'
$out = (& $setup -Action Install -Target $o -AllowDlaaOnly) -join "`n"
Assert ((Test-Path "$o\host64\winmm.dll") -and $out -match "WARNING: host64\\nvngx_dlssnr.dll is NVIDIA's original build.*-AllowDlaaOnly") 'dlssnr original + -AllowDlaaOnly: installed with a warning'
$global:ClarityFakeGpus = @('NVIDIA GeForce RTX 5080')
$chk = (& $setup -Action Check -Target $o) -join "`n"
Assert ($chk -match 'File prerequisites passed' -and $chk -notmatch 'nvngx_dlssnr') 'dlssnr original on RTX 50: passes, nothing to say'
foreach ($g in 'NVIDIA RTX A4000','NVIDIA TITAN RTX') {
    $global:ClarityFakeGpus = @($g); $chk = (& $setup -Action Check -Target $o) -join "`n"
    Assert ($chk -match "WARNING: host64\\nvngx_dlssnr.dll is NVIDIA's original build" -and $chk -match 'File prerequisites passed') "dlssnr original on $g (generation not known): warns, does not block"
}
$global:ClarityFakeGpus = @('NVIDIA GeForce RTX 3060'); $global:ClarityFakeSignature = 'HashMismatch'
$m = Fixture 'dlssnr other modified'; OtherDlssNr "$m\host64\nvngx_dlssnr.dll"
$chk = (& $setup -Action Check -Target $m) -join "`n"
Assert ($chk -match 'File prerequisites passed' -and $chk -match 'nvngx_dlssnr.dll is not the tested build' -and $chk -notmatch 'NEEDED|WARNING') 'dlssnr other modified build on RTX 30: passes with a note'
$global:ClarityFakeSignature = 'THROW'
$chk = (& $setup -Action Check -Target $m) -join "`n"
Assert ($chk -match 'File prerequisites passed' -and $chk -match 'not the tested build' -and $chk -notmatch 'NEEDED') 'dlssnr unknown build, signature cmdlet unavailable: passes with a note'
# Dependencies\ wins over a different host64\ copy: the user follows the fix and Install replaces the bad one
$global:ClarityFakeGpus = @('NVIDIA GeForce RTX 4070 Ti'); $global:ClarityFakeSignature = 'Valid'
if (!$haveTestedDlssNr) { 'SKIP: Dependencies dlssnr replacement (-NvidiaDir has no tested nvngx_dlssnr.dll)' } else {
$r = Fixture 'dlssnr replaced'; OtherDlssNr "$r\host64\nvngx_dlssnr.dll"; $bad = Hash "$r\host64\nvngx_dlssnr.dll"
$deps = Join-Path $Package 'Dependencies'; $depFile = Join-Path $deps 'nvngx_dlssnr.dll'
if (Test-Path -LiteralPath $depFile) { throw "The package under test already has $depFile; remove it first." }
New-Item -ItemType Directory $deps -Force | Out-Null; Copy-Item (Join-Path $NvidiaDir 'nvngx_dlssnr.dll') $depFile
try {
    $chk = (& $setup -Action Check -Target $r) -join "`n"
    Assert ($chk -notmatch 'NEEDED' -and $chk -match 'Dependencies\\nvngx_dlssnr.dll differs from host64\\nvngx_dlssnr.dll: Install replaces it') 'Dependencies dlssnr: Check announces the replacement, no refusal'
    & $setup -Action Install -Target $r | Out-Null
    Assert ((Hash "$r\host64\nvngx_dlssnr.dll") -eq (Hash $depFile)) 'Dependencies dlssnr: host64 copy replaced'
    $bk = (Get-ChildItem $r -Directory -Filter 'FFXI-Clarity-backup-*').FullName
    Assert ((Hash "$bk\host64\nvngx_dlssnr.dll") -eq $bad) 'Dependencies dlssnr: old host64 copy backed up'
    & $setup -Action Restore -Target $r -Backup $bk | Out-Null
    Assert ((Hash "$r\host64\nvngx_dlssnr.dll") -eq $bad) 'Dependencies dlssnr: restore put the old copy back'
} finally { Remove-Item -LiteralPath $depFile -Force }
}
$global:ClarityFakeGpus = @('NVIDIA GeForce RTX 4060'); $global:ClarityFakeSignature = 'HashMismatch'

# Windower 4: the bootloader sits inside the Windower folder and a profile starts its loader. Windower's 3D size
# is window size x supersampling; the installer must make it differ from the window and lock the depth filter to it.
function WindowerFixture($n, $profileXml) {
    $w = Join-Path $root $n; New-Item -ItemType Directory $w -Force | Out-Null
    [IO.File]::WriteAllText((Join-Path $w 'Windower.exe'), 'not a real exe')
    $b = Fixture "$n\loader"
    $xml = "<?xml version=`"1.1`" encoding=`"utf-8`"?>`r`n<settings>`r`n  <launcher>`r`n    <branch>stable</branch>`r`n  </launcher>`r`n" + ($profileXml -replace '\{LOADER\}', [Security.SecurityElement]::Escape("$b\fixture.exe").Replace('$','$$')) + "</settings>"
    [IO.File]::WriteAllText((Join-Path $w 'settings.xml'), $xml, [Text.UTF8Encoding]::new($true))
    @{ Windower = $w; Loader = $b; Settings = (Join-Path $w 'settings.xml') }
}
function WindowerXml($p) { [xml]((Get-Content -Raw $p) -replace '^\uFEFF?<\?xml[^>]*\?>', '') }
$wf = WindowerFixture 'windower basic' "  <profile name=`"`">`r`n    <width>2560</width>`r`n    <height>1440</height>`r`n    <args>--server 127.0.0.1 --user u --pass p</args>`r`n    <executable>{LOADER}</executable>`r`n  </profile>`r`n  <profile name=`"retail`">`r`n    <width>1920</width>`r`n    <height>1080</height>`r`n  </profile>`r`n"
$chk = (& $setup -Action Check -Target $wf.Loader) -join "`n"
Assert ($chk -match 'Windower profile \(default\): 2560x1440, 3D drawn at 4096x2304; Install sets supersampling=1.6, bumpmapping=true' -and $chk -notmatch 'retail') 'windower: found from the parent folder, only the profile starting this loader'
& $setup -Action Install -Target $wf.Loader | Out-Null
$x = WindowerXml $wf.Settings
$def = $x.settings.profile | Where-Object { $_.name -eq '' }; $ret = $x.settings.profile | Where-Object { $_.name -eq 'retail' }
Assert ($def.supersampling -eq '1.6' -and $def.bumpmapping -eq 'true' -and !$ret.supersampling -and !$ret.bumpmapping) 'windower: supersampling and bump mapping set in the matching profile only'
Assert ((Get-Content -Raw $wf.Settings) -match '^\uFEFF?<\?xml version="1.1"') 'windower: settings.xml keeps its own XML declaration'
$rs = Get-Content -Raw "$($wf.Loader)\ReShade.ini"
Assert ($rs -match 'FilterResolutionWidth=4096' -and $rs -match 'FilterResolutionHeight=2304') 'windower: depth filter follows the non-square 3D size'
$chk = (& $setup -Action Check -Target $wf.Loader) -join "`n"
Assert ($chk -match '3D drawn at 4096x2304; already set') 'windower: second Check reports nothing left to change'
$bk = (Get-ChildItem $wf.Loader -Directory -Filter 'FFXI-Clarity-backup-*').FullName
Assert (Test-Path -LiteralPath "$bk\windower-settings.xml") 'windower: original settings.xml kept in the backup'
& $setup -Action Restore -Target $wf.Loader -Backup $bk | Out-Null
$def = (WindowerXml $wf.Settings).settings.profile | Where-Object { $_.name -eq '' }
Assert (!$def.supersampling -and !$def.bumpmapping -and $def.width -eq '2560') 'windower: restore removes the values Install added'
# A value changed in the launcher after installing is kept by Restore
& $setup -Action Install -Target $wf.Loader | Out-Null
$bk = (Get-ChildItem $wf.Loader -Directory -Filter 'FFXI-Clarity-backup-*' | Where-Object { Test-Path -LiteralPath "$($_.FullName)\receipt.json" } | Sort-Object CreationTime | Select-Object -Last 1).FullName
[IO.File]::WriteAllText($wf.Settings, ((Get-Content -Raw $wf.Settings) -replace '<supersampling>1.6</supersampling>', '<supersampling>2</supersampling>'))
$out = (& $setup -Action Restore -Target $wf.Loader -Backup $bk) -join "`n"
$text = Get-Content -Raw $wf.Settings
Assert ($out -match '<supersampling> was changed after installation; kept' -and $text -match '<supersampling>2</supersampling>' -and $text -notmatch 'bumpmapping') 'windower: restore keeps a value changed since, reverts the rest'
# A user's supersampling above 1 is kept and sets the depth filter
& $setup -Action Install -Target $wf.Loader | Out-Null
Assert ((Get-Content -Raw "$($wf.Loader)\ReShade.ini") -match 'FilterResolutionWidth=5120' -and (Get-Content -Raw $wf.Settings) -match '<supersampling>2</supersampling>') 'windower: existing supersampling 2 kept, depth filter 5120x2880'
# Refusals: no profile starts this loader; a profile without a window size; a wrong -Windower folder
$wn = WindowerFixture 'windower other loader' "  <profile name=`"`">`r`n    <width>2560</width>`r`n    <height>1440</height>`r`n    <executable>pol.exe</executable>`r`n  </profile>`r`n"
$chk = (& $setup -Action Check -Target $wn.Loader) -join "`n"
Assert ($chk -match 'NEEDED: No Windower profile in .* starts a game from .*\(they start: .*pol\.exe\).*PlayOnline folder') 'windower: no matching profile is refused, naming what it starts and the fix'
$refused = $false; try { & $setup -Action Install -Target $wn.Loader | Out-Null } catch { $refused = $true }
Assert ($refused -and !(Test-Path "$($wn.Loader)\host64\winmm.dll")) 'windower: no matching profile, install writes nothing'
$wr = WindowerFixture 'windower no size' "  <profile name=`"`">`r`n    <executable>{LOADER}</executable>`r`n  </profile>`r`n"
$chk = (& $setup -Action Check -Target $wr.Loader) -join "`n"
Assert ($chk -match 'NEEDED: Windower profile \(default\) has no window resolution') 'windower: profile without a window size (none in the registry either) is refused'
$chk = (& $setup -Action Check -Target $f -Windower (Join-Path $root 'no such folder')) -join "`n"
Assert ($chk -match 'NEEDED: -Windower ".*no such folder" is not a folder') 'windower: a missing -Windower folder is a NEEDED line, not a crash'
$chk = (& $setup -Action Check -Target $f -Windower $f) -join "`n"
Assert ($chk -match 'NEEDED: No Windower.exe in') 'windower: -Windower pointing at another folder is refused'
# Retail: the profile starts pol.exe (unset executable), which Windower finds in the PlayOnline install folder from
# the registry. The package is installed there and Windower lives elsewhere, so -Windower is passed.
$rw = Join-Path $root 'retail windower'; New-Item -ItemType Directory $rw -Force | Out-Null
[IO.File]::WriteAllText((Join-Path $rw 'Windower.exe'), 'not a real exe')
[IO.File]::WriteAllText((Join-Path $rw 'settings.xml'), "<?xml version=`"1.0`" encoding=`"utf-8`"?>`r`n<settings>`r`n  <profile name=`"`">`r`n    <width>1920</width>`r`n    <height>1080</height>`r`n  </profile>`r`n</settings>")
$pol = Fixture 'retail\PlayOnlineViewer'; [IO.File]::WriteAllText((Join-Path $pol 'pol.exe'), 'not a real exe')
New-Item -ItemType Directory (Join-Path $root 'retail\FINAL FANTASY XI') -Force | Out-Null; [IO.File]::WriteAllText((Join-Path $root 'retail\FINAL FANTASY XI\FFXiMain.dll'), 'not a real dll')
$global:ClarityFakePolDir = $pol
try {
    $chk = (& $setup -Action Check -Target $pol -Windower $rw) -join "`n"
    Assert ($chk -match 'Windower profile \(default\): 1920x1080, 3D drawn at 3072x1728' -and $chk -notmatch 'NEEDED') 'windower retail: pol.exe found through the PlayOnline install folder'
    & $setup -Action Install -Target $pol -Windower $rw | Out-Null
    Assert ((Get-Content -Raw (Join-Path $rw 'settings.xml')) -match '<supersampling>1.6</supersampling>' -and (Get-Content -Raw "$pol\ReShade.ini") -match 'FilterResolutionWidth=3072' -and (Get-Content -Raw "$pol\ReShade.ini") -match 'FilterResolutionHeight=1728') 'windower retail: supersampling set, depth filter 3072x1728'
    $chk = (& $setup -Action Check -Target $pol) -join "`n"
    Assert ($chk -notmatch 'Windower') 'windower retail: without -Windower nothing is assumed'
    Assert (Test-Path (Join-Path $root 'retail\FINAL FANTASY XI\d3d8.dll')) 'windower retail: dgVoodoo also in the game folder'
} finally { $global:ClarityFakePolDir = $null }

# Multiboxing (rally510, 2026-11/12): one folder, a high-resolution main profile and a low-resolution alt profile.
# Without -OffProfile the two 3D sizes are refused; with it the alt profile is left alone and gets a Clarity-off launcher.
$mb = WindowerFixture 'windower multibox' "  <profile name=`"Main`">`r`n    <width>2560</width>`r`n    <height>1440</height>`r`n    <executable>{LOADER}</executable>`r`n  </profile>`r`n  <profile name=`"Alts`">`r`n    <width>1280</width>`r`n    <height>720</height>`r`n    <executable>{LOADER}</executable>`r`n  </profile>`r`n"
$chk = (& $setup -Action Check -Target $mb.Loader) -join "`n"
Assert ($chk -match 'NEEDED: Windower profiles starting from .* different 3D sizes') 'multibox: two sizes without -OffProfile are still refused'
$chk = (& $setup -Action Check -Target $mb.Loader -OffProfile 'Alts') -join "`n"
Assert ($chk -notmatch 'NEEDED' -and $chk -match "Windower profile 'Main': 2560x1440, 3D drawn at 4096x2304" -and $chk -match "Windower profile 'Alts': Clarity off\. Install writes FFXI-Clarity-multibox\\Start Alts - Clarity off\.cmd") 'multibox: -OffProfile Alts passes and names the launcher'
& $setup -Action Install -Target $mb.Loader -OffProfile 'Alts' | Out-Null
$x = WindowerXml $mb.Settings
$main = $x.settings.profile | Where-Object { $_.name -eq 'Main' }; $alts = $x.settings.profile | Where-Object { $_.name -eq 'Alts' }
Assert ($main.supersampling -eq '1.6' -and !$alts.supersampling -and !$alts.bumpmapping) 'multibox: settings.xml changed for the main profile only'
Assert ((Get-Content -Raw "$($mb.Loader)\ReShade.ini") -match 'FilterResolutionWidth=4096' -and (Get-Content -Raw "$($mb.Loader)\ReShade.ini") -match 'FilterResolutionHeight=2304') 'multibox: depth filter follows the main profile'
$launcher = "$($mb.Loader)\FFXI-Clarity-multibox\Start Alts - Clarity off.cmd"
Assert ((Test-Path -LiteralPath $launcher) -and (Get-Content -Raw -LiteralPath $launcher) -match ('"%~dp0Run-ClarityOff\.cmd" "' + [regex]::Escape("$($mb.Windower)\Windower.exe") + '" -p="Alts"')) 'multibox: launcher starts Windower.exe with -p="Alts" through Run-ClarityOff.cmd'
$entry = Get-Content -Raw -LiteralPath $launcher
Assert ($entry.Contains('-Verb RunAs') -and $entry.IndexOf('-Verb RunAs') -lt $entry.IndexOf('Run-ClarityOff.cmd') -and $entry.Contains('IsInRole')) 'multibox: elevation precedes the profile-local environment'
Assert ($entry.Contains('if not exist "%~dp0off\ReShade.ini" goto missing') -and $entry.Contains('if not exist "%~dp0off\Off.ini" goto missing') -and $entry -match '(?s):missing.*pause\r\nexit /b 2') 'multibox: fail closed for a missing off configuration'
# Windower main: Install writes a plain .cmd per active profile that elevates first, then starts the profile with
# ReShade's input hooks off (the key leak fix, stock ReShade, no launcher program).
$onEntry = "$($mb.Loader)\FFXI-Clarity-multibox\Start Main - Clarity on.cmd"
Assert (Test-Path -LiteralPath $onEntry) 'windower keys: Install writes "Start Main - Clarity on.cmd" for the active profile'
$onText = Get-Content -Raw -LiteralPath $onEntry
Assert ($onText.Contains('-Verb RunAs') -and $onText.IndexOf('-Verb RunAs') -lt $onText.IndexOf('RESHADE_DISABLE_INPUT_HOOK=1') -and $onText.Contains('set "RESHADE_DISABLE_INPUT_HOOK=1"')) 'windower keys: elevation precedes the input-hook switch'
Assert ($onText.Contains('start "" /D "' + $mb.Windower + '" "' + "$($mb.Windower)\Windower.exe" + '" -p="Main"') -and $onText -notmatch 'RESHADE_BASE_PATH_OVERRIDE') 'windower keys: starts Windower.exe -p="Main" with Clarity on'
Assert (!(Test-Path -LiteralPath "$($mb.Loader)\FFXI-Clarity-multibox\Start Alts - Clarity on.cmd")) 'windower keys: no on-launcher for an -OffProfile profile'
Assert (!(Get-ChildItem "$($mb.Loader)" -Recurse -Filter *.exe | Where-Object { $_.Name -match 'Clarity' })) 'no Clarity launcher program is installed'
Assert ($onText -notmatch 'chcp' -and [Text.Encoding]::UTF8.GetByteCount($onText) -eq $onText.Length) 'windower keys: an ASCII launcher is left without a code page line'
$off = "$($mb.Loader)\FFXI-Clarity-multibox"
$runOff = Get-Content -Raw "$off\Run-ClarityOff.cmd"
Assert ($runOff -match 'set "RESHADE_BASE_PATH_OVERRIDE=%~dp0off"' -and $runOff -match 'RESHADE_DISABLE_NETWORK_HOOK=1' -and $runOff.Contains("`r`n")) 'multibox: Run-ClarityOff.cmd points ReShade at off\ (CRLF)'
Assert ($runOff.Contains('if /i "%~nx1"=="Windower.exe"') -and $runOff.Contains('IsInRole') -and $runOff.IndexOf('IsInRole') -lt $runOff.IndexOf('set "RESHADE_BASE_PATH_OVERRIDE')) 'multibox: Run-ClarityOff.cmd refuses Windower.exe without administrator rights before setting anything'
Assert ((Get-Content -Raw "$off\off\ReShade.ini") -match '(?m)^PresetPath=\.\\Off\.ini' -and (Get-Content -Raw "$off\off\Off.ini") -match '(?m)^Techniques=\r?$') 'multibox: off\ holds an empty preset'
Assert (!(Get-ChildItem "$off\off" -File | Where-Object { $_.Extension -in '.addon32','.addon','.fx','.fxh' })) 'multibox: off\ holds no add-ons or shaders'
Assert ((Get-Content -Raw "$($mb.Loader)\ReShade.ini") -notmatch 'BasePath') 'multibox: the main ReShade.ini has no BasePath that would win over the override'
$bk = (Get-ChildItem $mb.Loader -Directory -Filter 'FFXI-Clarity-backup-*').FullName
& $setup -Action Restore -Target $mb.Loader -Backup $bk | Out-Null
Assert (!(Test-Path -LiteralPath $launcher) -and !(Test-Path "$off\Run-ClarityOff.cmd") -and !((WindowerXml $mb.Settings).settings.profile | Where-Object { $_.name -eq 'Main' }).supersampling) 'multibox: restore removes the launchers and puts settings.xml back'
# Comma-separated through Install.cmd's single -File argument, and the refusals
$mb3 = WindowerFixture 'windower multibox three' "  <profile name=`"Main`">`r`n    <width>2560</width>`r`n    <height>1440</height>`r`n    <executable>{LOADER}</executable>`r`n  </profile>`r`n  <profile name=`"Alt One`">`r`n    <width>1280</width>`r`n    <height>720</height>`r`n    <executable>{LOADER}</executable>`r`n  </profile>`r`n  <profile name=`"Alt:Two`">`r`n    <width>1024</width>`r`n    <height>768</height>`r`n    <executable>{LOADER}</executable>`r`n  </profile>`r`n"
& $setup -Action Install -Target $mb3.Loader -OffProfile 'Alt One, Alt:Two' | Out-Null
Assert ((Test-Path -LiteralPath "$($mb3.Loader)\FFXI-Clarity-multibox\Start Alt One - Clarity off.cmd") -and (Get-Content -Raw -LiteralPath "$($mb3.Loader)\FFXI-Clarity-multibox\Start Alt_Two - Clarity off.cmd") -match '-p="Alt:Two"') 'multibox: comma-separated names, file-name characters replaced, real name kept'
$chk = (& $setup -Action Check -Target $mb.Loader -OffProfile 'alts') -join "`n"
Assert ($chk -notmatch 'NEEDED' -and $chk -match "Windower profile 'Alts': Clarity off") 'multibox: profile names match without case, the launcher uses the real name'
$chk = (& $setup -Action Check -Target $mb.Loader -OffProfile 'Alt') -join "`n"
Assert ($chk -match "NEEDED: -OffProfile `"Alt`" is not a Windower profile that starts a game from .*Profiles there: 'Main', 'Alts'") 'multibox: an unknown profile name is refused and the real names listed'
$chk = (& $setup -Action Check -Target $mb.Loader -OffProfile 'Main,Alts') -join "`n"
Assert ($chk -match 'NEEDED: Every Windower profile that starts a game from .* is in -OffProfile') 'multibox: switching every profile off is refused'
$chk = (& $setup -Action Check -Target $f -OffProfile 'Alts') -join "`n"
Assert ($chk -match 'NEEDED: -OffProfile names Windower profiles, but no Windower folder was found') 'multibox: -OffProfile without Windower is refused'
$refused = $false; try { & $setup -Action Install -Target $mb.Loader -OffProfile 'Nope' | Out-Null } catch { $refused = $true }
Assert ($refused -and !(Test-Path "$($mb.Loader)\FFXI-Clarity-multibox\Start Nope - Clarity off.cmd")) 'multibox: a refused -OffProfile writes nothing'

# Retail PlayOnline / Steam without a loader (played on Steam retail 2026-10-22). pol.exe runs the game, but FFXiMain.dll
# resolves d3d8.dll in the FINAL FANTASY XI folder: dgVoodoo and its config must be there too, and a DirectDraw
# wrapper beside pol.exe (ReShade in the PlayOnline menus, crash at the hand-over) is refused.
function RetailFixture($n) {
    $p = Fixture "$n\PlayOnlineViewer"; [IO.File]::WriteAllText((Join-Path $p 'pol.exe'), 'not a real exe')
    $g = Join-Path $root "$n\FINAL FANTASY XI"; New-Item -ItemType Directory $g -Force | Out-Null; [IO.File]::WriteAllText((Join-Path $g 'FFXiMain.dll'), 'not a real dll')
    @{ Pol = $p; Game = $g }
}
$rp = RetailFixture 'retail plain'
$global:ClarityFakePolDir = $rp.Pol; $global:ClarityFakeGameDir = $rp.Game
$global:ClarityFakeFfxiReg = @{ '0001' = 2560; '0002' = 1440; '0003' = 3840; '0004' = 2160 }
try {
    $chk = (& $setup -Action Check -Target $rp.Pol) -join "`n"
    Assert ($chk -match 'Retail PlayOnline: FFXI loads Direct3D 8 from .*FINAL FANTASY XI' -and $chk -match 'depth filter: Install sets 3840x2160' -and $chk -notmatch 'NEEDED|WARNING') 'retail: detected from the registry, game folder and background size announced'
    & $setup -Action Install -Target $rp.Pol | Out-Null
    Assert ((Hash "$($rp.Game)\d3d8.dll") -eq (Hash (Join-Path $Package 'payload\d3d8.dll')) -and (Hash "$($rp.Pol)\d3d8.dll") -eq (Hash (Join-Path $Package 'payload\d3d8.dll'))) 'retail: dgVoodoo beside pol.exe and in the game folder'
    Assert ((Get-Content -Raw "$($rp.Game)\dgVoodoo.conf") -eq (Get-Content -Raw "$($rp.Pol)\dgVoodoo.conf") -and (Get-Content -Raw "$($rp.Game)\dgVoodoo.conf") -match 'OutputAPI=d3d11_fl11_0') 'retail: same D3D11 dgVoodoo.conf in the game folder'
    $rs = Get-Content -Raw "$($rp.Pol)\ReShade.ini"
    Assert ($rs -match 'FilterResolutionWidth=3840' -and $rs -match 'FilterResolutionHeight=2160') 'retail: depth filter follows the registry background size'
    $bk = (Get-ChildItem $rp.Pol -Directory -Filter 'FFXI-Clarity-backup-*').FullName
    & $setup -Action Restore -Target $rp.Pol -Backup $bk | Out-Null
    Assert (!(Test-Path "$($rp.Game)\d3d8.dll") -and !(Test-Path "$($rp.Game)\dgVoodoo.conf") -and (Test-Path "$($rp.Game)\FFXiMain.dll")) 'retail: restore takes dgVoodoo out of the game folder, game files untouched'
    # Found without the registry too: FINAL FANTASY XI beside the PlayOnline folder (Steam layout)
    $global:ClarityFakePolDir = $null
    Assert (((& $setup -Action Check -Target $rp.Pol) -join "`n") -match 'Retail PlayOnline: FFXI loads Direct3D 8 from') 'retail: sibling FINAL FANTASY XI folder found without the registry'
    $global:ClarityFakePolDir = $rp.Pol
    # Another dgVoodoo build in the game folder is replaced with a backup, and Restore puts it back
    try {
    $rd = RetailFixture 'retail other dgvoodoo'; $global:ClarityFakePolDir = $rd.Pol; $global:ClarityFakeGameDir = $rd.Game
    [IO.File]::WriteAllBytes("$($rd.Game)\d3d8.dll", [IO.File]::ReadAllBytes((Join-Path $Package 'payload\d3d8.dll')) + [byte[]](1,2,3)); $before = Hash "$($rd.Game)\d3d8.dll"
    Assert (((& $setup -Action Check -Target $rd.Pol) -join "`n") -match 'd3d8.dll in .*FINAL FANTASY XI is dgVoodoo .*Install replaces it') 'retail: other dgVoodoo in the game folder announced'
    & $setup -Action Install -Target $rd.Pol | Out-Null
    $bk = (Get-ChildItem $rd.Pol -Directory -Filter 'FFXI-Clarity-backup-*').FullName
    Assert ((Hash "$bk\game\d3d8.dll") -eq $before) 'retail: game-folder d3d8.dll backed up under game\'
    & $setup -Action Restore -Target $rd.Pol -Backup $bk | Out-Null
    Assert ((Hash "$($rd.Game)\d3d8.dll") -eq $before) 'retail: restore puts the game-folder d3d8.dll back'
    } catch { if ("$_" -match 'virus|potentially unwanted|Windows security blocked') { 'SKIP: retail other dgVoodoo (antivirus on this PC blocked the altered stand-in copy the test makes; nothing shipped is involved)' } else { throw } }
    # Refusals, no writes: dgVoodoo's DirectDraw beside pol.exe; another wrapper in the game folder
    $rw2 = RetailFixture 'retail ddraw'; $global:ClarityFakePolDir = $rw2.Pol; $global:ClarityFakeGameDir = $rw2.Game
    Copy-Item (Join-Path $Package 'payload\d3d8.dll') "$($rw2.Pol)\DDraw.dll"; Copy-Item (Join-Path $Package 'payload\d3d8.dll') "$($rw2.Pol)\D3DImm.dll"
    $chk = (& $setup -Action Check -Target $rw2.Pol) -join "`n"
    Assert ($chk -match 'NEEDED: DDraw.dll and D3DImm.dll beside pol.exe are DirectDraw wrapper code.*crashes when PlayOnline starts FFXI.*Move DDraw.dll and D3DImm.dll out') 'retail: DirectDraw wrapper beside pol.exe refused, naming the crash and the fix'
    $refused = $false; try { & $setup -Action Install -Target $rw2.Pol | Out-Null } catch { $refused = $true }
    Assert ($refused -and !(Test-Path "$($rw2.Pol)\host64\winmm.dll") -and !(Test-Path "$($rw2.Game)\d3d8.dll")) 'retail: DirectDraw wrapper, install writes nothing'
    $rw3 = RetailFixture 'retail dxvk'; $global:ClarityFakePolDir = $rw3.Pol; $global:ClarityFakeGameDir = $rw3.Game
    [IO.File]::WriteAllText("$($rw3.Game)\d3d9.dll", 'x')
    Assert (((& $setup -Action Check -Target $rw3.Pol) -join "`n") -match 'NEEDED: d3d9.dll in .*FINAL FANTASY XI belongs to another graphics mod') 'retail: other wrapper in the game folder refused'
    # Background equal to the window: warned, not refused; an explicit -DepthFilter wins over the registry
    $global:ClarityFakePolDir = $rp.Pol; $global:ClarityFakeGameDir = $rp.Game
    $global:ClarityFakeFfxiReg = @{ '0001' = 2560; '0002' = 1440; '0003' = 2560; '0004' = 1440 }
    $chk = (& $setup -Action Check -Target $rp.Pol) -join "`n"
    Assert ($chk -match 'WARNING: FFXI''s background resolution equals the window size' -and $chk -notmatch 'NEEDED') 'retail: background equal to the window warned'
    & $setup -Action Install -Target $rp.Pol -DepthFilter 4096 | Out-Null
    Assert ((Get-Content -Raw "$($rp.Pol)\ReShade.ini") -match 'FilterResolutionHeight=4096') 'retail: explicit -DepthFilter wins over the registry'
} finally { $global:ClarityFakePolDir = $null; $global:ClarityFakeGameDir = $null; $global:ClarityFakeFfxiReg = $null }

# An older VORT already in the reused reshade-shaders\ root: Clarity's VORT is not put on the search path as well
# (two copies make every VORT include ambiguous, X3067, and one fails to compile on each start).
$vo = Fixture 'old vort'
New-Item -ItemType Directory "$vo\reshade-shaders\Shaders" -Force | Out-Null
Copy-Item $feedFx "$vo\reshade-shaders\Shaders\DLSS5_Feed.fx"; [IO.File]::WriteAllText("$vo\reshade-shaders\Shaders\vort_Motion.fx", '// older VORT')
[IO.File]::WriteAllText("$vo\ReShade.ini", "[GENERAL]`r`nEffectSearchPaths=.\reshade-shaders\Shaders\**`r`nTextureSearchPaths=.\reshade-shaders\Textures\**`r`n")
Assert (((& $setup -Action Check -Target $vo) -join "`n") -match 'DLSS5_Feed.fx and VORT: it stays the effect root, and only textures are added') 'old VORT: Check says the existing VORT is used'
& $setup -Action Install -Target $vo | Out-Null
$rs = Get-Content -Raw "$vo\ReShade.ini"
Assert ($rs.Contains('EffectSearchPaths=.\reshade-shaders\Shaders\**' + "`r`n") -and $rs.Contains('TextureSearchPaths=.\reshade-shaders\Textures\**,.\ffxi-clarity-shaders\Textures\**')) 'old VORT: no second VORT on the effect path, textures added'

# dgVoodoo 2.87.2 (1.2.x's build) crashes on some RTX 50 PCs: it is replaced with its own message, and restorable
if ($OldD3d8) {
    $o2 = Fixture 'old dgvoodoo'; Copy-Item -LiteralPath $OldD3d8 -Destination "$o2\d3d8.dll"; $old = Hash "$o2\d3d8.dll"
    $chk = (& $setup -Action Check -Target $o2) -join "`n"
    Assert ($chk -match 'd3d8.dll is dgVoodoo 2.87.2 \(shipped by Clarity 1.2.x\).*Install replaces it with dgVoodoo 2.87.5' -and $chk -notmatch 'NEEDED') 'dgVoodoo 2.87.2: Check announces the upgrade'
    & $setup -Action Install -Target $o2 | Out-Null
    Assert ((Hash "$o2\d3d8.dll") -eq (Hash (Join-Path $Package 'payload\d3d8.dll'))) 'dgVoodoo 2.87.2: replaced with the shipped 2.87.5'
    $bk = (Get-ChildItem $o2 -Directory -Filter 'FFXI-Clarity-backup-*').FullName
    & $setup -Action Restore -Target $o2 -Backup $bk | Out-Null
    Assert ((Hash "$o2\d3d8.dll") -eq $old) 'dgVoodoo 2.87.2: restore puts it back'
} else { 'SKIP: dgVoodoo 2.87.2 upgrade (pass -OldD3d8)' }

Remove-Variable ClarityFakeGpus, ClarityFakeRegistryGpus, ClarityFakeSignature, ClarityFakePolDir, ClarityFakeGameDir, ClarityFakeFfxiReg -Scope Global
Remove-Item $root -Recurse -Force
# VanaCore on the game's own Direct3D 8: ReShade beside VanaCore.exe, dgVoodoo in the FINAL FANTASY XI folder (its
# FFXiMain.dll is loaded by full path, which looks for d3d8.dll there), the 3D size from the profile ini.
function VanaFixture($n, [string[]]$ini) {
    $v = Fixture "$n\Vanacore"; [IO.File]::WriteAllText((Join-Path $v 'VanaCore.exe'), 'not a real exe')
    $g = Join-Path $root "$n\Game\FINAL FANTASY XI"; New-Item -ItemType Directory $g -Force | Out-Null; [IO.File]::WriteAllText((Join-Path $g 'FFXiMain.dll'), 'not a real dll')
    [IO.File]::WriteAllLines("$v\vanacore.aaaa.ini", $ini, [Text.Encoding]::Unicode)
    @{ Dir = $v; Game = $g; Ini = "$v\vanacore.aaaa.ini" }
}
$d8 = '[client]','ffxi=..\Game\FINAL FANTASY XI','[graphics]','renderer=d3d8','[ffxi]','resolution.game=2560x1440','resolution.background=3072x3072'
$pd3d8 = Hash (Join-Path $Package 'payload\d3d8.dll')
$vc = VanaFixture 'vanacore d3d8' $d8
$chk = (& $setup -Action Check -Target $vc.Dir) -join "`n"
Assert ($chk -match 'VanaCore: FFXI loads Direct3D 8 from .*Game\\FINAL FANTASY XI' -and $chk -match 'depth filter: Install sets 3072x3072' -and $chk -match 'turn bump mapping on' -and $chk -notmatch 'NEEDED|Windower on retail') 'vanacore: game folder and 3D size read from the profile (UTF-16 ini)'
& $setup -Action Install -Target $vc.Dir -VanaCoreIni $vc.Ini | Out-Null
Assert ((Hash "$($vc.Game)\d3d8.dll") -eq $pd3d8 -and (Get-Content -Raw "$($vc.Game)\dgVoodoo.conf") -match 'OutputAPI=d3d11_fl11_0' -and (Test-Path "$($vc.Dir)\dxgi.dll") -and !(Test-Path "$($vc.Game)\dxgi.dll")) 'vanacore: dgVoodoo in the game folder, ReShade beside VanaCore.exe'
Assert ((Get-Content -Raw "$($vc.Dir)\ReShade.ini") -match 'FilterResolutionWidth=3072') 'vanacore: depth filter follows the profile'
Assert (!(Get-ChildItem $vc.Game -Filter 'FFXI-Clarity-write-test-*')) 'vanacore: write test leaves nothing behind'
Assert ($chk -match 'Install adds that line to vanacore\.aaaa\.ini') 'vanacore: check says the profile gets d3d8.ignore=0'
function TestIni($f,$s,$k){$in=$false;foreach($line in [IO.File]::ReadAllLines($f)){if($line -match '^\s*\[([^\]]+)\]'){$in=$Matches[1] -eq $s;continue};if($in -and $line -match ('^\s*'+[regex]::Escape($k)+'\s*=\s*(.*)$')){return $Matches[1].Trim()}}}
$vb2 = [IO.File]::ReadAllBytes($vc.Ini)
Assert ((TestIni $vc.Ini 'graphics' 'd3d8.ignore') -eq '0' -and $vb2[0] -eq 0xFF -and $vb2[1] -eq 0xFE -and (TestIni $vc.Ini 'graphics' 'renderer') -eq 'd3d8') 'vanacore: install adds d3d8.ignore=0 under [graphics] and keeps the UTF-16 encoding'
Assert (((& $setup -Action Check -Target $vc.Dir -VanaCoreIni $vc.Ini) -join "`n") -notmatch 'Install adds that line') 'vanacore: a profile that already has d3d8.ignore=0 is left alone'
Add-Content -LiteralPath $vc.Ini -Value "[launcher]`r`nrewritten=1" -Encoding Unicode
$bk = (Get-ChildItem $vc.Dir -Directory -Filter 'FFXI-Clarity-backup-*').FullName
& $setup -Action Restore -Target $vc.Dir -Backup $bk | Out-Null
Assert (!(Test-Path "$($vc.Game)\d3d8.dll") -and !(Test-Path "$($vc.Dir)\dxgi.dll") -and (Test-Path "$($vc.Game)\FFXiMain.dll")) 'vanacore: restore takes everything out again'
Assert ($null -eq (TestIni $vc.Ini 'graphics' 'd3d8.ignore') -and (TestIni $vc.Ini 'launcher' 'rewritten') -eq '1' -and (TestIni $vc.Ini 'graphics' 'renderer') -eq 'd3d8') 'vanacore: restore takes only the d3d8.ignore line out of a profile the launcher rewrote'
# VanaCore's own defaults: no background set is 2048x2048, no ffxi= is the install in the registry
$vr = VanaFixture 'vanacore defaults' @('[client]','attached=0'); $global:ClarityFakePolDir = 'C:\nowhere'; $global:ClarityFakeGameDir = $vr.Game
$chk = (& $setup -Action Check -Target $vr.Dir) -join "`n"
Assert ($chk -match 'Install sets 2048x2048' -and $chk -notmatch 'NEEDED') 'vanacore: defaults, game folder from the registry'
$global:ClarityFakePolDir = $null; $global:ClarityFakeGameDir = $null
Assert (((& $setup -Action Check -Target $vr.Dir) -join "`n") -match 'NEEDED: The FINAL FANTASY XI folder') 'vanacore: game folder not found is refused'
foreach ($case in @(@('d3d12', ($d8 -replace 'renderer=d3d8','renderer=d3d12'), 'NEEDED: VanaCore draws the game with its own renderer'), @('auto', ($d8 -replace 'background=3072x3072','background=auto-150'), "NEEDED: This VanaCore profile's background resolution is 'auto-150'"))) {
    $vx = VanaFixture "vanacore $($case[0])" $case[1]
    Assert (((& $setup -Action Check -Target $vx.Dir) -join "`n") -match $case[2]) "vanacore: $($case[0]) refused with the reason"
    $refused = $false; try { & $setup -Action Install -Target $vx.Dir | Out-Null } catch { $refused = $true }
    Assert ($refused -and !(Test-Path "$($vx.Dir)\dxgi.dll") -and !(Test-Path "$($vx.Game)\d3d8.dll")) "vanacore: $($case[0]), install writes nothing"
}
# Two profiles: a DX12 one beside the DX8 one is ignored; two DX8 ones with different sizes need a name
$v2 = VanaFixture 'vanacore two' $d8
[IO.File]::WriteAllLines("$($v2.Dir)\vanacore.bbbb.ini", ($d8 -replace 'renderer=d3d8','renderer=d3d12'))
Assert (((& $setup -Action Check -Target $v2.Dir) -join "`n") -notmatch 'NEEDED') 'vanacore: a DX12 profile beside the DX8 one does not block it'
[IO.File]::WriteAllLines("$($v2.Dir)\vanacore.bbbb.ini", ($d8 -replace '3072x3072','4096x4096'))
Assert (((& $setup -Action Check -Target $v2.Dir) -join "`n") -match 'NEEDED: These VanaCore profiles draw the 3D scene at different sizes') 'vanacore: two sizes refused'
Assert (((& $setup -Action Check -Target $v2.Dir -VanaCoreIni 'vanacore.bbbb.ini') -join "`n") -match 'Install sets 4096x4096') 'vanacore: -VanaCoreIni picks the profile'
# A start script's bootloader in the same folder is the game process
$vb = VanaFixture 'vanacore boot' (@('[client]','bootloader=xiloader.exe') + $d8[1..6]); [IO.File]::WriteAllText("$($vb.Dir)\xiloader.exe", 'x')
& $setup -Action Install -Target $vb.Dir | Out-Null
Assert ((Hash "$($vb.Game)\d3d8.dll") -eq $pd3d8) 'vanacore: bootloader profile also gets dgVoodoo in the game folder'

# Restore after the programs rewrote their own settings (ReShade does on every run, so does Test.cmd): it goes
# through, keeps the changed copy, and still refuses a changed program file.
$rr = Fixture 'restore after play'; [IO.File]::WriteAllText("$rr\ReShade.ini", "[GENERAL]`r`nPresetPath=.\Mine.ini`r`n")
& $setup -Action Install -Target $rr | Out-Null
$bk = (Get-ChildItem $rr -Directory -Filter 'FFXI-Clarity-backup-*').FullName
Add-Content "$rr\ReShade.ini" "`r`n[OVERLAY]`r`nShowClock=1"; Add-Content "$rr\host64\ReShade.ini" "`r`n; rewritten by ReShade"; Add-Content "$rr\host64\OptiScaler.ini" "`r`n; rewritten"; Add-Content "$rr\FFXI-Clarity-multibox\off\ReShade.ini" "`r`n; rewritten by an alt window"
& $setup -Action Restore -Target $rr -Backup $bk | Out-Null
Assert ((Get-Content -Raw "$rr\ReShade.ini") -eq "[GENERAL]`r`nPresetPath=.\Mine.ini`r`n" -and !(Test-Path "$rr\host64\winmm.dll") -and !(Test-Path "$rr\dxgi.dll")) 'restore after play: goes through, your original ReShade.ini is back'
Assert (@(Get-ChildItem $rr -Recurse -Filter ReShade.ini | Where-Object { $_.FullName -match 'changed-settings' -and (Get-Content -Raw $_.FullName) -match 'ShowClock=1' }).Count -eq 1) 'restore after play: the changed ReShade.ini is kept under changed-settings'
$rq = Fixture 'restore changed program'; & $setup -Action Install -Target $rq | Out-Null; $bk = (Get-ChildItem $rq -Directory -Filter 'FFXI-Clarity-backup-*').FullName
Add-Content "$rq\FFXI-Clarity-multibox\Run-ClarityOff.cmd" "rem edited"; $refused = $false; try { & $setup -Action Restore -Target $rq -Backup $bk | Out-Null } catch { $refused = "$_" -match 'Changed since installation' }
Assert ($refused -and (Test-Path "$rq\host64\winmm.dll")) 'restore: a changed program file still stops it before any write'
# --- fixes from the 1.3.9 bug hunt ---
# VanaCore profile: one line changes and every other byte stays, whatever the encoding; Restore gives the file back.
function VanaBytes($n, [byte[]]$bytes) { $f = VanaFixture $n $d8; [IO.File]::WriteAllBytes($f.Ini, $bytes); $f }
function SameBytes([byte[]]$a, [byte[]]$b) { [Convert]::ToBase64String($a) -eq [Convert]::ToBase64String($b) }
$sjis = [Text.Encoding]::GetEncoding(932)
$body = "[client]`r`nffxi=..\Game\FINAL FANTASY XI`r`n; " + [string][char]0x30D7 + [char]0x30ED + [char]0x30D5 + [char]0x30A1 + [char]0x30A4 + [char]0x30EB + [char]0x8868 + "`r`n[graphics]`r`nrenderer=d3d8`r`n[ffxi]`r`nresolution.background=3072x3072`r`n"
$cases = @(
    @('shift-jis', $sjis.GetBytes($body)),
    @('utf-8 no mark', [Text.UTF8Encoding]::new($false).GetBytes($body)),
    @('utf-8 with mark', ([byte[]](0xEF, 0xBB, 0xBF) + [Text.UTF8Encoding]::new($false).GetBytes($body))),
    @('utf-16 big-endian', ([byte[]](0xFE, 0xFF) + [Text.Encoding]::BigEndianUnicode.GetBytes($body))),
    @('unix line ends', [Text.Encoding]::ASCII.GetBytes(($body -replace '[^\x00-\x7F]', '?' -replace "`r`n", "`n"))),
    @('graphics last, no line end', [Text.Encoding]::ASCII.GetBytes("[client]`r`nffxi=..\Game\FINAL FANTASY XI`r`n[ffxi]`r`nresolution.background=3072x3072`r`n[graphics]")),
    @('no graphics section', [Text.Encoding]::ASCII.GetBytes("[client]`r`nffxi=..\Game\FINAL FANTASY XI`r`n[ffxi]`r`nresolution.background=3072x3072`r`n")),
    @('header with a comment', [Text.Encoding]::ASCII.GetBytes("[client]`r`nffxi=..\Game\FINAL FANTASY XI`r`n[graphics] ; mine`r`nrenderer=d3d8`r`n[ffxi]`r`nresolution.background=3072x3072`r`n")),
    @('no graphics, no final line end', [Text.Encoding]::ASCII.GetBytes("[client]`r`nffxi=..\Game\FINAL FANTASY XI`r`n[ffxi]`r`nresolution.background=3072x3072")),
    @('was set in another section too', [Text.Encoding]::ASCII.GetBytes("[boot]`r`nd3d8.ignore=0`r`n[client]`r`nffxi=..\Game\FINAL FANTASY XI`r`n[graphics]`r`nrenderer=d3d8`r`n[ffxi]`r`nresolution.background=3072x3072`r`n")),
    @('was set to 1', [Text.Encoding]::ASCII.GetBytes("[client]`r`nffxi=..\Game\FINAL FANTASY XI`r`n[graphics]`r`nrenderer=d3d8`r`n  d3d8.ignore = 1   `r`n[ffxi]`r`nresolution.background=3072x3072`r`n"))
)
foreach ($case in $cases) {
    $f = VanaBytes "vb $($case[0])" $case[1]
    & $setup -Action Install -Target $f.Dir -VanaCoreIni $f.Ini | Out-Null
    $after = [IO.File]::ReadAllBytes($f.Ini)
    $added = [Text.Encoding]::GetEncoding(28591).GetString($after) -replace "`0", ''
    $lost = $false; if ($case[0] -notmatch 'utf-16|was set|no graphics, no final') { $o = [Text.Encoding]::GetEncoding(28591).GetString($case[1]); $lost = ($added -replace 'd3d8\.ignore=0\r?\n?', '' -replace '\[graphics\]\r?\n?', '') -ne ($o -replace '\[graphics\]\r?\n?', '') }
    Assert ($added -match '(?m)^d3d8\.ignore=0\r?$' -and @([regex]::Matches($added, '\[graphics\]')).Count -eq 1 -and !$lost -and (Test-Path "$($f.Game)\d3d8.dll")) "vanacore profile ($($case[0])): d3d8.ignore=0 goes in, nothing else changes"
    & $setup -Action Restore -Target $f.Dir -Backup (Get-ChildItem $f.Dir -Directory -Filter 'FFXI-Clarity-backup-*').FullName | Out-Null
    $back = [IO.File]::ReadAllBytes($f.Ini)
    $same = SameBytes $back ([byte[]]$case[1])
    Assert $same "vanacore profile ($($case[0])): Restore gives the file back byte for byte"
}
# A profile the launcher rewrote between Install and Restore: only our line goes.
$f = VanaBytes 'vb rewritten' ([Text.Encoding]::ASCII.GetBytes("[client]`r`nffxi=..\Game\FINAL FANTASY XI`r`n[graphics]`r`nrenderer=d3d8`r`n[ffxi]`r`nresolution.background=3072x3072`r`n"))
& $setup -Action Install -Target $f.Dir -VanaCoreIni $f.Ini | Out-Null
[IO.File]::WriteAllText($f.Ini, "[graphics]`nd3d8.ignore=0`nrenderer=d3d8`n[client]`nffxi=..\Game\FINAL FANTASY XI`n[ffxi]`nresolution.background=3072x3072`nfps=30`n", [Text.ASCIIEncoding]::new())
& $setup -Action Restore -Target $f.Dir -Backup (Get-ChildItem $f.Dir -Directory -Filter 'FFXI-Clarity-backup-*').FullName | Out-Null
Assert ([IO.File]::ReadAllText($f.Ini) -eq "[graphics]`nrenderer=d3d8`n[client]`nffxi=..\Game\FINAL FANTASY XI`n[ffxi]`nresolution.background=3072x3072`nfps=30`n") 'vanacore profile: after the launcher rewrote it, Restore takes out only the d3d8.ignore line'
# Rewritten by the launcher, with the line elsewhere too and in capitals: only the one under [graphics] is touched.
$f = VanaBytes 'vb rewritten value' ([Text.Encoding]::ASCII.GetBytes("[client]`r`nffxi=..\Game\FINAL FANTASY XI`r`n[graphics]`r`nrenderer=d3d8`r`nd3d8.ignore=1`r`n[ffxi]`r`nresolution.background=3072x3072`r`n"))
& $setup -Action Install -Target $f.Dir -VanaCoreIni $f.Ini | Out-Null
[IO.File]::WriteAllText($f.Ini, "[boot]`nd3d8.ignore=0`n[Graphics]`nrenderer=d3d8`nD3D8.Ignore = 0`n[client]`nffxi=..\Game\FINAL FANTASY XI`n[ffxi]`nresolution.background=3072x3072`n", [Text.ASCIIEncoding]::new())
& $setup -Action Restore -Target $f.Dir -Backup (Get-ChildItem $f.Dir -Directory -Filter 'FFXI-Clarity-backup-*').FullName | Out-Null
Assert ([IO.File]::ReadAllText($f.Ini) -ceq "[boot]`nd3d8.ignore=0`n[Graphics]`nrenderer=d3d8`nd3d8.ignore=1`n[client]`nffxi=..\Game\FINAL FANTASY XI`n[ffxi]`nresolution.background=3072x3072`n") 'vanacore profile: after a rewrite, Restore gives the earlier value back under [graphics] and leaves the same key elsewhere alone'
Assert (!@(Get-ChildItem $f.Dir -Recurse -Filter '*.clarity-tmp').Count) 'vanacore profile: no temporary file is left behind'
# A game folder the profile names but that is not there must not become the retail install from the registry.
$f = VanaFixture 'vb gone' ($d8 -replace 'ffxi=.*', 'ffxi=..\Nowhere\FINAL FANTASY XI'); $global:ClarityFakePolDir = 'C:\nowhere'; $global:ClarityFakeGameDir = $f.Game
Assert (((& $setup -Action Check -Target $f.Dir) -join "`n") -match 'NEEDED: The FINAL FANTASY XI folder') 'vanacore: a named game folder that is missing is refused, not replaced by the registry one'
$global:ClarityFakePolDir = $null; $global:ClarityFakeGameDir = $null
# Restore: files the programs rewrite, a path as people paste it, and a second run after an interrupted one.
$rs = Fixture 'restore more'; & $setup -Action Install -Target $rs | Out-Null; $bk = (Get-ChildItem $rs -Directory -Filter 'FFXI-Clarity-backup-*').FullName
[IO.File]::WriteAllText("$rs\dgVoodoo.conf", "[General]`r`nOutputAPI = d3d11_fl11_0`r`n[DirectX]`r`nVRAM = 2048`r`n"); $preset = @(Get-ChildItem "$rs\presets" -Filter '*.ini')[0].FullName; Add-Content $preset "`r`n; saved by ReShade"
Move-Item "$rs\dxgi.dll" "$rs\dxgi.moved"   # as an interrupted Restore leaves it: a file Install added is already gone
& $setup -Action Restore -Target "$rs\" -Backup "`"$bk\`" " | Out-Null
Assert (!(Test-Path "$rs\host64\winmm.dll") -and !(Test-Path "$rs\dgVoodoo.conf") -and !(Test-Path $preset)) 'restore: goes through with a rewritten dgVoodoo.conf and preset, a quoted path with a backslash, and a file already taken out'
Assert (@(Get-ChildItem $rs -Recurse -Filter dgVoodoo.conf | Where-Object { $_.FullName -match 'FFXI-Clarity-removed-' }).Count -eq 1) 'restore: the rewritten dgVoodoo.conf is kept beside the removed files'
& $setup -Action Restore -Target $rs -Backup $bk | Out-Null
Assert (!(Test-Path "$rs\host64\winmm.dll")) 'restore: running it again on a finished restore is accepted and changes nothing'
# Windower start scripts: nothing reaches cmd's parser.
$mbx = WindowerFixture 'windower names' "  <profile name=`"Main`">`r`n    <width>2560</width>`r`n    <height>1440</height>`r`n    <executable>{LOADER}</executable>`r`n  </profile>`r`n  <profile name=`"A&amp;calc`">`r`n    <width>2560</width>`r`n    <height>1440</height>`r`n    <executable>{LOADER}</executable>`r`n  </profile>`r`n  <profile name=`"Alt(1)`">`r`n    <width>2560</width>`r`n    <height>1440</height>`r`n    <executable>{LOADER}</executable>`r`n  </profile>`r`n  <profile name=`"Alt_1_`">`r`n    <width>2560</width>`r`n    <height>1440</height>`r`n    <executable>{LOADER}</executable>`r`n  </profile>`r`n"
$chk = (& $setup -Action Check -Target $mbx.Loader -Windower $mbx.Windower) -join "`n"
Assert ($chk -match "profile 'A&calc': its name has a character a \.cmd file cannot carry" -and $chk -match "same file name as another profile's \(Start Alt_1_ - Clarity on\.cmd\)" -and $chk -notmatch 'NEEDED') 'windower keys: an ampersand in a name and two names with one file name are told, not written'
$chk = (& $setup -Action Check -Target $mbx.Loader -Windower $mbx.Windower -OffProfile 'A&calc') -join "`n"
Assert ($chk -match 'NEEDED: -OffProfile "A&calc"') 'multibox: -OffProfile with an ampersand is refused at Check'
& $setup -Action Install -Target $mbx.Loader -Windower $mbx.Windower | Out-Null
$made = @(Get-ChildItem "$($mbx.Loader)\FFXI-Clarity-multibox" -Filter 'Start*.cmd' | ForEach-Object Name | Sort-Object)
Assert (($made -join '|') -eq 'Start Alt_1_ - Clarity on.cmd|Start Main - Clarity on.cmd' -and (Get-Content -Raw "$($mbx.Loader)\FFXI-Clarity-multibox\Start Alt_1_ - Clarity on.cmd") -match '-p="Alt\(1\)"') 'windower keys: file names carry no cmd characters, the profile name inside stays exact'
Assert (!(@(Get-ChildItem "$($mbx.Loader)\FFXI-Clarity-multibox" -Filter '*.cmd' | ForEach-Object { Get-Content -Raw $_.FullName }) -match '&calc')) 'windower keys: no start script carries the ampersand name'
Assert ((Get-Content -Raw "$($mbx.Loader)\FFXI-Clarity-multibox\Start Main - Clarity on.cmd") -match '(?s)if not exist "[^"]+" goto missing.*exit /b 0\r\n:missing.*pause\r\nexit /b 2') 'windower keys: a missing Windower.exe is said in the window instead of ending silently'
# --- fixes from the final review ---
# A profile file name with a space, and one that does not start with "vanacore": Install takes them, so Restore must.
$f = VanaFixture 'vb names' $d8; Copy-Item $f.Ini "$($f.Dir)\vanacore.aaaa - Copy.ini"
& $setup -Action Install -Target $f.Dir | Out-Null
$bk = (Get-ChildItem $f.Dir -Directory -Filter 'FFXI-Clarity-backup-*').FullName
$out = (& $setup -Action Restore -Backup $bk) -join "`n"   # no -Target, as Restore.cmd runs it from a package kept elsewhere
Assert ($out -match 'Restored original files' -and !(Test-Path "$($f.Dir)\dxgi.dll") -and (Get-Content -Raw "$($f.Dir)\vanacore.aaaa - Copy.ini") -notmatch 'd3d8\.ignore' -and (Test-Path "$bk\restored.txt")) 'restore: works without -Target from a package kept elsewhere, with a space in a profile name, and marks the backup'
$f = VanaFixture 'vb main' $d8; Rename-Item $f.Ini 'main.ini'
& $setup -Action Install -Target $f.Dir -VanaCoreIni "$($f.Dir)\main.ini" | Out-Null
& $setup -Action Restore -Target $f.Dir -Backup (Get-ChildItem $f.Dir -Directory -Filter 'FFXI-Clarity-backup-*').FullName | Out-Null
Assert (!(Test-Path "$($f.Dir)\dxgi.dll") -and (Get-Content -Raw "$($f.Dir)\main.ini") -notmatch 'd3d8\.ignore') 'restore: a profile named with -VanaCoreIni that is not called vanacore.*.ini is restored too'
# A VanaCore folder where no profile starts the game from it is not a pass; a read-only profile is said at Check.
$f = VanaFixture 'vb retail only' ($d8 + '[client]' -replace '^\[client\]$', "[client]`r`nretail=1")
Assert (((& $setup -Action Check -Target $f.Dir) -join "`n") -match 'NEEDED: VanaCore\.exe is in this folder, but none of its profiles') 'vanacore: a folder whose only profile is retail=1 is refused with the reason'
$f = VanaFixture 'vb readonly' $d8; (Get-Item $f.Ini).IsReadOnly = $true
Assert (((& $setup -Action Check -Target $f.Dir) -join "`n") -match 'NEEDED: VanaCore profile vanacore\.aaaa\.ini is marked read-only') 'vanacore: a read-only profile is refused at Check, not at Install'
(Get-Item $f.Ini).IsReadOnly = $false
# Install twice, then Restore: the first run says another backup is left; a repeated Restore says nothing untrue.
$mb2 = WindowerFixture 'windower twice' "  <profile name=`"Main`">`r`n    <width>2560</width>`r`n    <height>1440</height>`r`n    <executable>{LOADER}</executable>`r`n  </profile>`r`n"
& $setup -Action Install -Target $mb2.Loader -Windower $mb2.Windower | Out-Null
Add-Content "$($mb2.Loader)\dlss5-feed.cfg" "`r`nmine=1"; Start-Sleep -Milliseconds 1100
& $setup -Action Install -Target $mb2.Loader -Windower $mb2.Windower | Out-Null
$bks = @(Get-ChildItem $mb2.Loader -Directory -Filter 'FFXI-Clarity-backup-*' | Sort-Object CreationTime -Descending)
if ($bks.Count -eq 2) {
    $out = (& $setup -Action Restore -Target $mb2.Loader -Backup $bks[0].FullName) -join "`n"
    Assert ($out -match 'NOTE: Install was run more than once here' -and $out.Contains($bks[1].FullName) -and (Test-Path "$($mb2.Loader)\dxgi.dll")) 'restore: after two Install runs the newest backup names the one still to restore'
    $out = (& $setup -Action Restore -Target $mb2.Loader -Backup $bks[1].FullName) -join "`n"
    Assert ($out -notmatch 'NOTE:' -and !(Test-Path "$($mb2.Loader)\dxgi.dll") -and (Get-Content -Raw $mb2.Settings) -notmatch 'supersampling') 'restore: the older backup then takes everything out'
    $out = (& $setup -Action Restore -Target $mb2.Loader -Backup $bks[1].FullName) -join "`n"
    Assert ($out -notmatch 'was changed after installation|were put back|retained in' -and $out -match 'already as before') 'restore: a repeated run says nothing untrue'
} else { 'SKIP: two-install restore (second Install made no new backup)' }
# -OffProfile with a name given twice, and an unnamed default profile without a size.
$mb4 = WindowerFixture 'windower default' "  <profile name=`"`">`r`n    <executable>{LOADER}</executable>`r`n  </profile>`r`n  <profile name=`"Main`">`r`n    <width>2560</width>`r`n    <height>1440</height>`r`n    <executable>{LOADER}</executable>`r`n  </profile>`r`n  <profile name=`"Alts`">`r`n    <width>1280</width>`r`n    <height>720</height>`r`n    <executable>{LOADER}</executable>`r`n  </profile>`r`n"
$chk = (& $setup -Action Check -Target $mb4.Loader -Windower $mb4.Windower -OffProfile 'Alts,Alts') -join "`n"
Assert ($chk -notmatch 'NEEDED' -and $chk -match 'profile \(default\) has no window resolution and is left out') 'multibox: a doubled -OffProfile name and an unsized default profile do not stop the README recipe'
Assert ((Get-Content -Raw "$Package\payload\FFXI-Clarity-multibox\Run-NoReShadeKeys.cmd") -match '(?s)if /i "%~nx1"=="Windower\.exe" \(.*Clarity on\.cmd') 'windower keys: Run-NoReShadeKeys.cmd sends Windower users to the start script'
Assert ((Get-Content -Raw "$PackageRoot\Clarity Setup.cmd") -match 'if not exist "%~dp0Files\\ClaritySetup\.ps1"') 'setup window: started alone from inside the zip, it says to extract first'
# Ashita multiboxing: -Ashita <folder> makes -OffProfile name boot profiles; each gets an elevating Clarity-off start script.
$ax = Fixture 'ashita off'; $ash = Join-Path $root 'ashita root'; [void][IO.Directory]::CreateDirectory("$ash\config\boot"); [IO.File]::WriteAllText("$ash\Ashita-cli.exe", 'x')
foreach ($n in 'main', 'alt', 'my alt') { [IO.File]::WriteAllLines("$ash\config\boot\$n.ini", @('[ashita.boot]', 'file = x')) }
$chk = (& $setup -Action Check -Target $ax -Ashita $ash -OffProfile 'alt,my alt.ini') -join "`n"
Assert ($chk -notmatch 'NEEDED' -and $chk -match "Ashita profile 'alt': Clarity off\. Install writes FFXI-Clarity-multibox\\Start alt - Clarity off\.cmd" -and $chk -match "Ashita profile 'my alt': Clarity off") 'ashita multibox: -Ashita with -OffProfile passes and names the start scripts'
& $setup -Action Install -Target $ax -Ashita $ash -OffProfile 'alt,my alt.ini' | Out-Null
$l = Get-Content -Raw -LiteralPath "$ax\FFXI-Clarity-multibox\Start my alt - Clarity off.cmd"
Assert ($l.Contains('"%~dp0Run-ClarityOff.cmd" "' + "$ash\Ashita-cli.exe" + '" "my alt.ini"') -and (Test-Path -LiteralPath "$ax\FFXI-Clarity-multibox\Start alt - Clarity off.cmd") -and !(Test-Path -LiteralPath "$ax\FFXI-Clarity-multibox\Start main - Clarity off.cmd")) 'ashita multibox: the start script runs Ashita-cli.exe with the boot file through Run-ClarityOff.cmd, for the named profiles only'
Assert ($l.Contains('-Verb RunAs') -and $l.IndexOf('-Verb RunAs') -lt $l.IndexOf('Run-ClarityOff.cmd" "') -and $l.Contains('is missing: Ashita-cli.exe,')) 'ashita multibox: administrator rights come first, and a missing Ashita-cli.exe is said'
$runOff = Get-Content -Raw "$ax\FFXI-Clarity-multibox\Run-ClarityOff.cmd"
Assert ($runOff.Contains('if /i "%~nx1"=="Ashita-cli.exe" set "CLARITY_ADMIN=1"') -and $runOff.IndexOf('if defined CLARITY_ADMIN') -lt $runOff.IndexOf('set "RESHADE_BASE_PATH_OVERRIDE')) 'ashita multibox: Run-ClarityOff.cmd refuses Ashita-cli.exe without administrator rights before setting anything'
$bk = (Get-ChildItem $ax -Directory -Filter 'FFXI-Clarity-backup-*')[0].FullName; & $setup -Action Restore -Target $ax -Backup $bk | Out-Null
Assert (!(Test-Path -LiteralPath "$ax\FFXI-Clarity-multibox\Start alt - Clarity off.cmd")) 'ashita multibox: restore removes the start scripts'
$chk = (& $setup -Action Check -Target $ax -Ashita $ash -OffProfile 'nope') -join "`n"
Assert ($chk -match "NEEDED: -OffProfile `"nope`" is not an Ashita profile" -and $chk -match "'alt'") 'ashita multibox: an unknown profile is refused and the real names listed'
$chk = (& $setup -Action Check -Target $ax -Ashita "$root\no ashita here" -OffProfile 'alt') -join "`n"
Assert ($chk -match 'NEEDED: No Ashita-cli\.exe in ') 'ashita multibox: a folder without Ashita-cli.exe is refused'
# Launchers without account profiles: -OffProgram writes a start script for the launcher itself.
$px = Fixture 'off program'; $la = Join-Path $root 'launchers'; [void][IO.Directory]::CreateDirectory($la)
[IO.File]::WriteAllText("$la\Some-Launcher.exe", 'plain program'); [IO.File]::WriteAllText("$la\pol.exe", '<requestedExecutionLevel level="requireAdministrator"/>')
$chk = (& $setup -Action Check -Target $px -OffProgram "$la\Some-Launcher.exe|$la\pol.exe") -join "`n"
Assert ($chk -notmatch 'NEEDED' -and $chk -match 'Launcher Some-Launcher\.exe: Install writes FFXI-Clarity-multibox\\Start Some-Launcher - Clarity off\.cmd' -and $chk -match 'Start PlayOnline - Clarity off\.cmd') 'off program: Check names the start scripts'
& $setup -Action Install -Target $px -OffProgram "$la\Some-Launcher.exe|$la\pol.exe" | Out-Null
$plain = Get-Content -Raw -LiteralPath "$px\FFXI-Clarity-multibox\Start Some-Launcher - Clarity off.cmd"; $admin = Get-Content -Raw -LiteralPath "$px\FFXI-Clarity-multibox\Start PlayOnline - Clarity off.cmd"
Assert ($plain.Contains('"%~dp0Run-ClarityOff.cmd" "' + "$la\Some-Launcher.exe" + '"') -and !$plain.Contains('RunAs') -and $plain.Contains('goto missing')) 'off program: a launcher that needs no administrator rights is started without an administrator prompt'
Assert ($admin.Contains('"%~dp0Run-ClarityOff.cmd" "' + "$la\pol.exe" + '"') -and $admin.Contains('-Verb RunAs') -and $admin.IndexOf('-Verb RunAs') -lt $admin.IndexOf('Run-ClarityOff.cmd" "')) 'off program: a launcher that runs as administrator is raised first'
$chk = (& $setup -Action Check -Target $px -OffProgram "$la\nope.exe") -join "`n"
Assert ($chk -match 'NEEDED: -OffProgram: there is no ') 'off program: a missing launcher is refused'
[IO.File]::WriteAllLines("$ash\config\boot\a,b.ini", @('[ashita.boot]', 'file = x'))
$chk = (& $setup -Action Check -Target $ax -Ashita $ash -OffProfile 'a,b|alt|') -join "`n"
Assert ($chk -notmatch 'NEEDED' -and $chk -match "Ashita profile 'a,b': Clarity off" -and $chk -match "Ashita profile 'alt': Clarity off") 'multibox: names separated by | (the setup window) may hold a comma'
Push-Location $la; try { $chk = (& $setup -Action Check -Target $px -OffProgram '.\Some-Launcher.exe') -join "`n" } finally { Pop-Location }
Assert ($chk -notmatch 'NEEDED' -and $chk -match 'Launcher Some-Launcher\.exe') 'off program: a relative path is accepted'
'All installer tests passed.'
