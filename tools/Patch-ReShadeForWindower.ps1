<#
.SYNOPSIS
  Makes the Windower build of the game-side ReShade dxgi.dll: the stock 32-bit ReShade with its
  SetWindowsHookExA / SetWindowsHookExW hooks switched off. Nothing else in the file changes.

.DESCRIPTION
  Why: Windower keeps FFXI's own keyboard hook out of the game. When the game calls SetWindowsHookEx for
  WH_KEYBOARD, Windower's hook on that function checks the return address, sees the call comes from the game
  (FFXiMain.dll and friends) and hands back a dummy handle, so every key goes through Windower's filter first
  (console, binds). ReShade loads later (when dgVoodoo creates its Direct3D 11 device) and hooks the same
  function in front of Windower. From then on the game's call reaches Windower from inside dxgi.dll, the
  return-address check fails, FFXI's real keyboard hook is installed and it sees every key before Windower
  can block it: console text lands in the chat line, a Ctrl+Space bind opens chat, and so on.

  How: ReShade hooks a user32 function when its own export table has an export of the same name
  (hook_manager.cpp, install_internal). This script renames those two exports to SetWindowsHookExB and
  SetWindowsHookExX, which user32 does not have, so ReShade never hooks them. The export name table stays
  sorted, so every other lookup into the DLL works as before. UnhookWindowsHookEx stays hooked; with no
  registrations recorded it only passes the call on.

  Cost: ReShade can no longer wrap a keyboard hook the game installs itself. Under Windower that hook is
  Windower's to manage anyway, which is why only Windower installs get this build.

.EXAMPLE
  tools\Patch-ReShadeForWindower.ps1 -Path stack\dxgi.dll -OutFile dist\...\payload\windower\dxgi.dll
#>
param(
    [Parameter(Mandatory)][string]$Path,
    [Parameter(Mandatory)][string]$OutFile
)
$ErrorActionPreference = 'Stop'
$b = [IO.File]::ReadAllBytes((Resolve-Path -LiteralPath $Path).Path)
function U16($o) { [BitConverter]::ToUInt16($b, $o) }
function U32($o) { [BitConverter]::ToUInt32($b, $o) }

if ((U16 0) -ne 0x5A4D) { throw "$Path is not a PE file." }
$pe = [int](U32 0x3C)
if ((U32 $pe) -ne 0x4550) { throw "$Path has no PE header." }
$numSections = U16 ($pe + 6)
$optSize = U16 ($pe + 20)
$opt = $pe + 24
$magic = U16 $opt
if ($magic -ne 0x10B) { throw "$Path is not a 32-bit DLL (optional header magic 0x$('{0:X}' -f $magic)); the game-side ReShade is 32-bit." }
$exportRva = U32 ($opt + 96)
if ($exportRva -eq 0) { throw "$Path has no export table." }
$secTable = $opt + $optSize
function Off([uint32]$rva) {
    for ($i = 0; $i -lt $numSections; $i++) {
        $s = $secTable + 40 * $i
        $va = U32 ($s + 12); $vsize = U32 ($s + 8); $raw = U32 ($s + 20); $rawSize = U32 ($s + 16)
        $size = [Math]::Max($vsize, $rawSize)
        if ($rva -ge $va -and $rva -lt $va + $size) { return [int]($rva - $va + $raw) }
    }
    throw "RVA 0x$('{0:X}' -f $rva) is outside every section."
}
$exp = Off $exportRva
$count = U32 ($exp + 24)
$namesTable = Off (U32 ($exp + 32))
$names = @(); $offsets = @()
for ($i = 0; $i -lt $count; $i++) {
    $o = Off (U32 ($namesTable + 4 * $i)); $e = $o
    while ($b[$e] -ne 0) { $e++ }
    $names += [Text.Encoding]::ASCII.GetString($b, $o, $e - $o); $offsets += $o
}
if (($names -contains 'SetWindowsHookExB') -and ($names -contains 'SetWindowsHookExX')) { throw "$Path is already the Windower build." }
$patched = 0
foreach ($pair in @(@('SetWindowsHookExA', [byte][char]'B'), @('SetWindowsHookExW', [byte][char]'X'))) {
    $i = [Array]::IndexOf($names, $pair[0])
    if ($i -lt 0) { throw "$Path has no $($pair[0]) export: not a ReShade build this script knows." }
    $b[$offsets[$i] + $pair[0].Length - 1] = $pair[1]
    $names[$i] = $pair[0].Substring(0, $pair[0].Length - 1) + [char]$pair[1]
    $patched++
}
# The loader finds exports by binary search over this table, so it must stay in ordinal (byte) order.
for ($i = 1; $i -lt $names.Count; $i++) {
    if ([string]::CompareOrdinal($names[$i - 1], $names[$i]) -ge 0) { throw "Export names would be out of order at $($names[$i - 1]) / $($names[$i]); nothing written." }
}
[void][IO.Directory]::CreateDirectory((Split-Path ([IO.Path]::GetFullPath($OutFile)) -Parent))
[IO.File]::WriteAllBytes([IO.Path]::GetFullPath($OutFile), $b)
"Wrote $OutFile ($patched exports renamed: SetWindowsHookExA -> SetWindowsHookExB, SetWindowsHookExW -> SetWindowsHookExX)."
