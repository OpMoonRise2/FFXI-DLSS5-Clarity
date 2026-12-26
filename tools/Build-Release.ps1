<#
.SYNOPSIS
  Assembles the redistributable FFXI-DLSS5-Clarity release folder and zip.

.PARAMETER StackDir
  A working FFXI bootloader that holds the stock third-party files: d3d8.dll (dgVoodoo2 2.87.5; 2.87.2 crashes on
  some RTX 50 PCs and is refused by known-good.json),
  dxgi.dll (ReShade 32-bit add-on build), dlss5-feed.addon32, ReshadeEffectShaderToggler.*,
  host64\dxgi.dll (ReShade 64-bit), host64\dlss5-feed-host64.exe, and DLSS5_Feed.fx, ReShade.fxh,
  ReShadeUI.fxh and vort_Shaders in reshade-shaders\ or ffxi-clarity-shaders\ (first folder that has each).

  Its host64\winmm.dll (OptiScaler, ffxi-clarity fork) and host64\nvngx.dll_dlssnr.dll (neural forwarder)
  are shipped as the tested binaries. They, the feeder pair (dlss5-feed.addon32 + host64\dlss5-feed-host64.exe,
  same Feeder release) and DLSS5_Feed.fx must match tools\known-good.json or the build stops: a release
  may only carry what was played on. 1.1.0 shipped a fresh forwarder build instead and regressed
  extra-pass quality.

  NVIDIA runtimes, LumeniteFX, Zenteon shaders, Display Commander and AdjustDepth are never copied:
  their licences do not allow it (see CREDITS.md).
#>
param(
    [Parameter(Mandatory)][string]$StackDir,
    [string]$Version = '1.4',
    [string]$ForkCommit = ''
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
$name = "FFXI-DLSS5-Clarity-$Version"
$out  = Join-Path $repo "dist\$name"
if (Test-Path -LiteralPath $out) { throw "$out already exists; bump -Version or delete it." }

function Hash($p) { $s=[IO.File]::OpenRead($p); $h=[Security.Cryptography.SHA256]::Create(); try { ([BitConverter]::ToString($h.ComputeHash($s))).Replace('-','') } finally { $s.Dispose(); $h.Dispose() } }
function Put($from, $rel) {
    if (!(Test-Path -LiteralPath $from)) { throw "Missing input: $from" }
    $to = Join-Path $out $rel; [void][IO.Directory]::CreateDirectory((Split-Path $to -Parent)); Copy-Item -LiteralPath $from -Destination $to
}

# Installer, docs, licences, presets
# Layout: the folder a user opens holds one file to start, Clarity Setup.cmd, and three folders. Files\ is the installer
# itself (scripts, payload, manifest); Advanced\ the command-line files; Docs\ the documents and licences.
Put (Join-Path $repo 'installer\Clarity Setup.cmd') 'Clarity Setup.cmd'
foreach ($f in 'Setup.ps1','Detection.ps1','ClaritySetup.ps1','CollectLogs.ps1','Artwork\Clarity.ico','Artwork\Clarity.png','Artwork\Elvaan.png','Artwork\Tarutaru.png','Artwork\Hume.png') { Put (Join-Path $repo "installer\$f") "Files\$f" }
foreach ($f in 'Install.cmd','Check.cmd','Restore.cmd','Test.cmd','CollectLogs.cmd') { Put (Join-Path $repo "installer\$f") "Advanced\$f" }
foreach ($f in 'README.md','DISCLAIMER.md','CREDITS.md','LIGHTING-EXTRAS.md','LICENSE') { Put (Join-Path $repo $f) "Docs\$f" }
Get-ChildItem (Join-Path $repo 'licenses') -File | ForEach-Object { Put $_.FullName "Docs\licenses\$($_.Name)" }
Put (Join-Path $repo 'presets\FFXI-Clarity.ini') 'Files\payload\FFXI-Clarity.ini'
Put (Join-Path $repo 'presets\Clarity-Lumenite-Strong.ini') 'Files\payload\presets\Clarity-Lumenite-Strong.ini'
Put (Join-Path $repo 'presets\Clarity-Lumenite-QuantMotion.ini') 'Files\payload\presets\Clarity-Lumenite-QuantMotion.ini'
# Multiboxing: launchers and the empty ReShade folder that Run-ClarityOff.cmd points game windows at (Clarity off).
foreach ($f in 'Run-ClarityOff.cmd','Run-NoReShadeKeys.cmd','off\ReShade.ini','off\Off.ini') { Put (Join-Path $repo "multibox\$f") "Files\payload\FFXI-Clarity-multibox\$f" }

# Redistributable binaries
foreach ($f in 'd3d8.dll','dxgi.dll','dlss5-feed.addon32','ReshadeEffectShaderToggler.addon32','ReshadeEffectShaderToggler.ini','host64\dxgi.dll','host64\dlss5-feed-host64.exe') {
    Put (Join-Path $StackDir $f) "Files\payload\$f"
}
foreach ($f in 'host64\winmm.dll','host64\nvngx.dll_dlssnr.dll') { Put (Join-Path $StackDir $f) "Files\payload\$f" }

# Tested configuration, written by Setup.ps1 only where the user has none (outside payload\ on purpose)
foreach ($f in 'OptiScaler.ini','host64-ReShade.ini','dlss5-feed.cfg') { Put (Join-Path $repo "defaults\$f") "Files\defaults\$f" }

if ((Get-Content -Raw (Join-Path $out 'Files\defaults\OptiScaler.ini')) -notmatch '(?m)^\s*ShortcutKey\s*=\s*0x75') { throw 'Regression guard: defaults\OptiScaler.ini lost the F6 menu key.' }

# Shaders: the feeder effect, ReShade.fxh (CC0-1.0) and VORT (MIT) only. A played-on stack can hold them in
# two folders (reshade-shaders\ for the active preset, ffxi-clarity-shaders\ from this package), so each
# piece comes from the first folder that has it. The feeder effect must match the shipped dlss5-feed.addon32.
$shaderDirs = 'reshade-shaders','ffxi-clarity-shaders' | ForEach-Object { Join-Path $StackDir $_ }
function FirstWith($rel) {
    foreach ($d in $shaderDirs) { if (Test-Path -LiteralPath (Join-Path $d $rel)) { return $d } }
    throw "Missing input: $rel in neither reshade-shaders\ nor ffxi-clarity-shaders\"
}
$fx = FirstWith 'Shaders\DLSS5_Feed.fx'
# (ReShadeUI.fxh is not shipped: no shader here includes it and upstream publishes no licence for it.)
foreach ($f in 'DLSS5_Feed.fx','ReShade.fxh') { Put (Join-Path $fx "Shaders\$f") "Files\payload\ffxi-clarity-shaders\Shaders\$f" }
$vort = FirstWith 'Shaders\vort_Shaders\vort_Motion.fx'
Put (Join-Path $vort 'Shaders\vort_Shaders\vort_Motion.fx') 'Files\payload\ffxi-clarity-shaders\Shaders\vort_Shaders\vort_Motion.fx'
Get-ChildItem (Join-Path $vort 'Shaders\vort_Shaders\Includes') -File | ForEach-Object { Put $_.FullName "Files\payload\ffxi-clarity-shaders\Shaders\vort_Shaders\Includes\$($_.Name)" }
Get-ChildItem (Join-Path $vort 'Textures\vort_Shaders') -File | ForEach-Object { Put $_.FullName "Files\payload\ffxi-clarity-shaders\Textures\vort_Shaders\$($_.Name)" }

# No-regression guard: shipped binaries and the feeder effect must be the tested ones
$known = Get-Content -Raw (Join-Path $PSScriptRoot 'known-good.json') | ConvertFrom-Json
foreach ($p in $known.PSObject.Properties) {
    $h = Hash (Join-Path $out "Files\$($p.Name)")
    if ($h -ne $p.Value) { throw "Regression guard: $($p.Name) is $h, tested build is $($p.Value). Refusing to package." }
}

[void][IO.Directory]::CreateDirectory((Join-Path $out 'Files\Dependencies'))
[IO.File]::WriteAllText((Join-Path $out 'Files\Dependencies\PUT-FILES-HERE.txt'),
  "The two NVIDIA files go here: nvngx_dlss.dll and nvngx_dlssnr.dll. Clarity is not allowed to include them.`r`n`r`nEasiest: start Clarity Setup.cmd and press Add NVIDIA files. It puts them here for you.`r`nWhere to get them and which nvngx_dlssnr.dll your card needs: Docs\README.md, Requirements.`r`n")

# Guard: nothing non-redistributable may slip in
$banned = 'nvngx_dlss.dll','nvngx_dlssnr.dll','lumenite_*','Zenteon*','zzz_display_commander*','*AdjustDepth*','DisplayCommander.ini'
foreach ($b in $banned) { if (Get-ChildItem $out -Recurse -File -Filter $b) { throw "Non-redistributable file in release: $b" } }

# Guard: every notice the shipped files need goes with them (the Feeder binaries build in MinHook, Dear ImGui
# and dlss5-bridge; several VORT includes carry no header of their own)
$notices = 'OptiScaler-GPL.txt','Feeder-MIT.txt','dlss5-bridge-MIT.txt','MinHook-BSD-2.txt','ImGui-MIT.txt','ReShade-BSD.txt',
           'REST-LICENSE.txt','VORT-MIT.txt','RenoDX_ATTRIBUTION.txt','dgVoodoo-readme.html'
foreach ($n in $notices) { if (!(Test-Path -LiteralPath (Join-Path $out "Docs\licenses\$n"))) { throw "Licence guard: Docs\licenses\$n is missing from the release." } }

$hashes = @{}
$filesDir = Join-Path $out 'Files'
Get-ChildItem $filesDir -Recurse -File | ForEach-Object { $hashes[$_.FullName.Substring($filesDir.Length + 1)] = Hash $_.FullName }
@{ Version = $Version; ForkCommit = $ForkCommit; Files = $hashes } | ConvertTo-Json -Depth 4 |
  Set-Content -LiteralPath (Join-Path $out 'Files\manifest.json') -Encoding UTF8

Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = "$out.zip"; if (Test-Path $zip) { Remove-Item $zip }
[IO.Compression.ZipFile]::CreateFromDirectory($out, $zip, [IO.Compression.CompressionLevel]::Optimal, $true)
"Built $zip  ($([math]::Round((Get-Item $zip).Length / 1MB)) MB)  SHA256 $(Hash $zip)"
