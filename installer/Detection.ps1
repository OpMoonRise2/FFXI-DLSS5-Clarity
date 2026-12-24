# VanaCore (also what the CatsEyeXI launcher starts): VanaCore.exe --ini <profile>.ini reads its settings from that
# profile ini alone (vanacore.ini only without --ini). [client] bootloader names a loader (xiloader) that becomes the
# game process. Without one, VanaCore logs in itself and starts a second VanaCore.exe as the game process. ReShade's
# dxgi.dll loads from beside that program, but FFXiMain.dll is loaded by its full path from the [client] ffxi folder
# (LOAD_WITH_ALTERED_SEARCH_PATH), so its d3d8.dll is looked for in the FINAL FANTASY XI folder, as on retail.
# retail=1 starts retail PlayOnline's pol.exe from the registry (VanaCore 0.9.72 and 0.9.81 source, 2026-12).
function Read-IniValue($path,$section,$key){
    if(![IO.File]::Exists($path)){return}
    $in=$false
    foreach($line in [IO.File]::ReadAllLines($path)){
        if($line -match '^\s*\[([^\]]+)\]'){$in=$Matches[1].Trim() -eq $section;continue}
        if($in -and $line -match ('^\s*'+[regex]::Escape($key)+'\s*=\s*(.*)$')){return $Matches[1].Trim().Trim('"')}
    }
}
# The program the game runs in for a VanaCore ini: its bootloader, retail pol.exe, or VanaCore.exe itself.
function Get-VanaCoreGame($dir,$ini){
    $boot=Get-VanaCoreSetting $dir $ini 'client' 'bootloader'
    if($boot){return $boot}
    if((Get-VanaCoreSetting $dir $ini 'client' 'retail') -eq '1'){return}   # retail profiles are skipped by Setup.ps1
    Join-Path $dir 'VanaCore.exe'
}
function Get-VanaCoreSetting($dir,$ini,$section,$key){
    if(!$ini){$ini='vanacore.ini'}
    Read-IniValue (Join-Path $dir $ini) $section $key
}
# The FINAL FANTASY XI folder a VanaCore profile loads: [client] ffxi, else the install Windows knows about.
function Get-VanaCoreGameFolder($dir,$ini){
    $set=Get-VanaCoreSetting $dir $ini 'client' 'ffxi'
    if($set){
        if(![IO.Path]::IsPathRooted($set)){$set=Join-Path $dir $set}
        $set=[IO.Path]::GetFullPath($set).TrimEnd('\')
        if(Test-Path -LiteralPath $set -PathType Container){return $set}
    }
    foreach($key in 'PlayOnlineUS','PlayOnlineEU','PlayOnline'){
        $f=(Get-ItemProperty -Path "HKLM:\SOFTWARE\WOW6432Node\$key\InstallFolder" -ErrorAction SilentlyContinue).'0001'
        if($f -and (Test-Path -LiteralPath (Join-Path $f 'FFXiMain.dll'))){return [IO.Path]::GetFullPath($f).TrimEnd('\')}
    }
}
# The size VanaCore's Direct3D 8 game draws its 3D scene at, as text: "4096x4096", or "auto..." for the display's.
function Get-VanaCoreBackground($dir,$ini){
    $named=Get-VanaCoreSetting $dir $ini 'ffxi' 'resolution.background'
    $w=Get-VanaCoreSetting $dir $ini 'ffxi.registry' '0003';$h=Get-VanaCoreSetting $dir $ini 'ffxi.registry' '0004'
    $numbered=if($w -and $h){"${w}x$h"}
    $first=(Get-VanaCoreSetting $dir $ini 'ffxi' 'registry.override') -eq '1'
    foreach($v in $(if($first){$numbered,$named}else{$named,$numbered})){if($v){return ($v -replace '\s','').ToLowerInvariant()}}
    '2048x2048'
}
# The ini a VanaCore entry runs with: the profile itself for VanaCore.exe, the one a .bat/.cmd passes otherwise.
function Get-VanaCoreIni($path,$profile){
    if([IO.Path]::GetFileName($path) -eq 'VanaCore.exe'){if($profile){return $profile};return 'vanacore.ini'}
    $cfg=@([regex]::Matches([IO.File]::ReadAllText($path),'(?i)\bvanacore[\w.-]*\.ini\b')|ForEach-Object Value|Sort-Object -Unique)
    if($cfg.Count -eq 1){return $cfg[0]}
}
# VanaCore's [graphics] renderer. Only d3d8 (the game's own Direct3D 8, VanaCore's default) loads dgVoodoo's d3d8.dll and
# so Clarity. d3d12 and d3d11 hand the game VanaCore's own Direct3D 8 device, and d3d9 a Direct3D 9 one: Clarity's
# files are never loaded there (2026-12 CatsEyeXI report, VanaCore 0.9.72).
function Get-VanaCoreRenderer($path,$profile){
    $ini=Get-VanaCoreIni $path $profile
    $r=Get-VanaCoreSetting (Split-Path $path) $ini 'graphics' 'renderer'
    if($r){$r.ToLowerInvariant()}else{'d3d8'}
}
function Get-Choices($file){
    $dir=Split-Path $file
    switch([IO.Path]::GetFileName($file)){
        'Windower.exe' {
            $xml=Read-LauncherProfiles $dir
            foreach($node in $xml.SelectNodes('/settings/profile')){$node.GetAttribute('name')}
        }
        'Ashita-cli.exe' {Get-ChildItem -LiteralPath "$dir\config\boot" -File -Filter *.ini | ForEach-Object Name}
        'VanaCore.exe' {
            # Profile inis (vanacore.<id>.ini from the CatsEyeXI launcher, or your own), else vanacore.ini itself.
            $inis=@(Get-ChildItem -LiteralPath $dir -File | Where-Object {$_.Name -match '^vanacore\..+\.ini$' -and $_.Name -ne 'vanacore.example.ini'} | ForEach-Object Name | Sort-Object)
            if($inis.Count){$inis}elseif([IO.File]::Exists("$dir\vanacore.ini")){'vanacore.ini'}else{''}
        }
        default {''}
    }
}
