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
        return   # named but not there: never fall back to another install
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
# The profile inis beside VanaCore.exe (vanacore.<id>.ini from the CatsEyeXI launcher, or your own), else vanacore.ini
# itself, else an empty name: VanaCore then runs on its defaults.
function Get-Choices($file){
    $dir=Split-Path $file
    $inis=@(Get-ChildItem -LiteralPath $dir -File | Where-Object {$_.Name -match '^vanacore\..+\.ini$' -and $_.Name -ne 'vanacore.example.ini'} | ForEach-Object Name | Sort-Object)
    if($inis.Count){$inis}elseif([IO.File]::Exists("$dir\vanacore.ini")){'vanacore.ini'}else{''}
}

# The person at the keyboard. Started "as administrator" from a Windows account that is not one, Windows asks for an
# administrator's password and runs the program as THAT account: its Desktop, Downloads and AppData are then the
# wrong place to look for the game and to put a shortcut or the support zip. This gives the folders of the account
# whose desktop is on screen (the owner of explorer.exe in this session; the console user where there is none).
# Other is $true only when that is a different account from the one this program runs as.
function Get-DeskUser {
    $me=[Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    $r=@{Other=$false;Name=$env:USERNAME;Home=$env:USERPROFILE;Local=$env:LOCALAPPDATA;Desktop=[Environment]::GetFolderPath('DesktopDirectory');Documents=[Environment]::GetFolderPath('MyDocuments');Downloads=$(if($env:USERPROFILE){Join-Path $env:USERPROFILE 'Downloads'})}
    try{
        $sid=$null
        $ex=@(Get-CimInstance Win32_Process -Filter "Name='explorer.exe' AND SessionId=$([Diagnostics.Process]::GetCurrentProcess().SessionId)" -ErrorAction Stop) | Select-Object -First 1
        if($ex){$sid=(Invoke-CimMethod -InputObject $ex -MethodName GetOwnerSid -ErrorAction Stop).Sid}
        if(!$sid){$n=(Get-CimInstance Win32_ComputerSystem -ErrorAction Stop).UserName;if($n){$sid=([Security.Principal.NTAccount]$n).Translate([Security.Principal.SecurityIdentifier]).Value}}
        if(!$sid -or $sid -eq $me){return $r}
        $prof=[Environment]::ExpandEnvironmentVariables([string](Get-ItemProperty -LiteralPath "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\$sid" -ErrorAction Stop).ProfileImagePath)
        if(!$prof -or ![IO.Directory]::Exists($prof)){return $r}
        # That account's own folder settings, read unexpanded: %USERPROFILE% in them is theirs, not this program's.
        # A Desktop or Documents folder that OneDrive moved (OneDrive\Desktop) is named here.
        $folders=@{}
        try{
            $k=[Microsoft.Win32.Registry]::Users.OpenSubKey("$sid\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders")
            if($k){foreach($v in 'Desktop','Personal','Local AppData','{374DE290-123F-4565-9164-39C4925E467B}'){$x=[string]$k.GetValue($v,$null,[Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames);if($x){$folders[$v]=[Environment]::ExpandEnvironmentVariables(($x -ireplace '%USERPROFILE%',$prof.Replace('$','$$')))}};$k.Close()}
        }catch{}
        $pick={param($v,$usual) $p=$folders[$v];if($p -and $p -notmatch '%' -and [IO.Directory]::Exists($p)){$p}else{Join-Path $prof $usual}}
        $r=@{Other=$true;Name=(Split-Path $prof -Leaf);Home=$prof;Local=(& $pick 'Local AppData' 'AppData\Local');Desktop=(& $pick 'Desktop' 'Desktop');Documents=(& $pick 'Personal' 'Documents');Downloads=(& $pick '{374DE290-123F-4565-9164-39C4925E467B}' 'Downloads')}
    }catch{}
    $r
}
