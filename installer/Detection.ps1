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
    if((Get-VanaCoreSetting $dir $ini 'client' 'retail') -eq '1'){return Find-Retail}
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
function Read-LauncherProfiles($dir){
    # Windower can retain an XML 1.1 declaration. Read its profile data without rewriting settings.
    $text=[IO.File]::ReadAllText((Join-Path $dir 'settings.xml'))
    $doc=New-Object Xml.XmlDocument
    $doc.XmlResolver=$null
    $doc.LoadXml(($text.TrimStart([char]0xFEFF) -replace '^<\?xml[^>]*\?>',''))
    return $doc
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
function Resolve-Game($path,$profile){
    $dir=Split-Path $path
    $value=''
    switch -Wildcard ([IO.Path]::GetFileName($path)){
        'Ashita-cli.exe' {
            $boot=$false;$found=$false
            foreach($line in [IO.File]::ReadAllLines("$dir\config\boot\$profile")){
                if($line -match '^\s*\[([^\]]+)\]'){$boot=$Matches[1] -eq 'ashita.boot'}
                if($boot -and $line -match '^\s*file\s*=\s*(.*)$'){$value=$Matches[1].Trim().Trim('"');$found=$true;break}
            }
            if(!$found){return}
        }
        'Windower.exe' {
            $doc=Read-LauncherProfiles $dir
            $n=@($doc.SelectNodes('/settings/profile')|Where-Object {$_.GetAttribute('name') -eq $profile})
            if($n.Count -ne 1){return}
            $e=$n[0].SelectSingleNode('executable')
            if($e){$value=$e.InnerText.Trim()}
            if(!$value){$value='pol.exe'}
            if($value -eq 'pol.exe' -and !(Test-Path -LiteralPath "$dir\pol.exe")){$value=''}
        }
        'pol.exe' {return $path}
        'VanaCore.exe' {
            $ini=Get-VanaCoreIni $path $profile
            if(![IO.File]::Exists((Join-Path $dir $ini))){return}
            $value=Get-VanaCoreGame $dir $ini
            if(!$value){return}
        }
        default {
            if($path -match '\.(bat|cmd)$'){
                $ini=Get-VanaCoreIni $path $profile
                if($ini -and (Test-Path -LiteralPath "$dir\$ini") -and [IO.File]::Exists("$dir\VanaCore.exe")){$value=Get-VanaCoreGame $dir $ini;if(!$value){return}}
            }
            if(!$value){
                $targets=@(foreach($folder in $dir,"$dir\bootloader"){if(Test-Path -LiteralPath $folder){Get-ChildItem -LiteralPath $folder -File | Where-Object Name -Match '^(xiloader[-.0-9]*|pol|horizon-loader|phoenix-loader)\.exe$'}})
                if($targets.Count -eq 1){return $targets[0].FullName}
                return
            }
        }
    }
    if(!$value){return Find-Retail}
    if($value -notmatch '\.exe$'){return}
    if(![IO.Path]::IsPathRooted($value)){$value=Join-Path $dir $value}
    if(Test-Path -LiteralPath $value -PathType Leaf){return [IO.Path]::GetFullPath($value)}
}
function Find-Retail([switch]$All) {
    $paths=@(foreach($key in 'PlayOnlineUS','PlayOnlineEU','PlayOnline'){
        $pol=(Get-ItemProperty -Path "HKLM:\SOFTWARE\WOW6432Node\$key\InstallFolder" -ErrorAction SilentlyContinue).'1000'
        if($pol -and (Test-Path -LiteralPath "$pol\pol.exe")){Join-Path $pol 'pol.exe'}
    })
    $paths=@($paths|Sort-Object -Unique)
    if($All){return $paths};if($paths.Count -eq 1){return $paths[0]}
}
function Sync-Game {
    $game.Clear()
    if($on.SelectedIndex -lt 0){return}
    $path=Resolve-Game $client.Text $profiles[$on.SelectedIndex]
    if(!$path){$log.Text='This profile has no working game path. Choose another saved profile or repair it in the launcher.';return}
    $game.Text=$path
}
function Get-SearchRoots {
    $HOME
    $env:ProgramFiles
    [Environment]::GetFolderPath('ProgramFilesX86')
    "$env:LOCALAPPDATA\Programs"
    foreach($drive in [IO.DriveInfo]::GetDrives()){
        if($drive.DriveType -ne 'Fixed' -or !$drive.IsReady){continue}
        $top=$drive.RootDirectory.FullName
        foreach($d in (Get-ChildItem -LiteralPath $top -Directory -ErrorAction SilentlyContinue)){
            if($d.Name -match '(?i)game|ffxi|xi$|^xi|ashita|windower|vanacore|playonline|squareenix|steam|horizon|catseye'){$d.FullName}
        }
    }
    foreach($base in 'HKCU:\Software','HKLM:\Software','HKLM:\Software\WOW6432Node'){
        Get-ItemProperty "$base\Microsoft\Windows\CurrentVersion\Uninstall\*" -ErrorAction SilentlyContinue |
          Where-Object {$_.DisplayName -match 'Ashita|Windower|VanaCore|Final Fantasy XI|PlayOnline|HorizonXI|CatsEyeXI' -and $_.InstallLocation -match '^[a-z]:\\'} |
          ForEach-Object InstallLocation
    }
}
function Get-LauncherFolders($roots,[int]$depth=4){
    $seen=@{}
    $queue=New-Object Collections.Queue
    foreach($root in $roots){if($root){$queue.Enqueue(@($root,0))}}
    while($queue.Count){
        $entry=$queue.Dequeue()
        $dir=$entry[0];$level=$entry[1]
        if($seen[$dir] -or ![IO.Directory]::Exists($dir)){continue}
        $seen[$dir]=$true
        $dir
        if($level -ge $depth){continue}
        try{$children=[IO.Directory]::GetDirectories($dir)}catch{continue}
        foreach($child in $children){
            $leaf=[IO.Path]::GetFileName($child)
            if($leaf -match '^\.|backup|archive|^old$|^node_modules$|^windows$|^rom\d*$|^logs$|^cache$|^addons$|^plugins$|^screenshots$'){continue}
            if($level -eq 0 -and $dir -in @($HOME,$env:ProgramFiles,[Environment]::GetFolderPath('ProgramFilesX86')) -and $leaf -notmatch 'ashita|windower|vanacore|xi|game|squareenix|playonline|steam'){continue}
            if($level -gt 0 -and $leaf -notmatch 'ashita|windower|vanacore|xi|game|client|server|launcher|squareenix|playonline|steam|common|horizon|catseye|^bin$|^install'){continue}
            try{if(([IO.File]::GetAttributes($child) -band [IO.FileAttributes]::ReparsePoint) -eq 0){$queue.Enqueue(@($child,($level+1)))}}catch{continue}
        }
    }
}
function Get-ClientCatalog([string[]]$Roots){
    $files=@{}
    if(!$Roots){
        $Roots=@(Get-SearchRoots)
        foreach($retail in (Find-Retail -All)){$files[$retail]='Retail'}
        $shell=New-Object -ComObject WScript.Shell
        foreach($special in 'DesktopDirectory','CommonDesktopDirectory','Programs','CommonPrograms'){
            $folder=[Environment]::GetFolderPath($special)
            if(!$folder){continue}
            foreach($lnk in (Get-ChildItem -LiteralPath $folder -Filter '*.lnk' -Recurse -File -ErrorAction SilentlyContinue)){
                try{
                    $target=$shell.CreateShortcut($lnk.FullName).TargetPath
                    if($target -match '^[a-z]:\\.*\\(Ashita-cli|Windower|VanaCore[\w.-]*)\.(exe|bat|cmd)$' -and [IO.File]::Exists($target)){$Roots+=Split-Path $target}
                }catch{continue}
            }
        }
    }
    foreach($dir in (Get-LauncherFolders $Roots)){
        foreach($name in 'Ashita-cli.exe','Windower.exe','VanaCore.exe'){
            $file=[IO.Path]::Combine($dir,$name)
            if(![IO.File]::Exists($file)){continue}
            switch($name){
                'Ashita-cli.exe' {$files[$file]='Ashita'}
                'Windower.exe' {$files[$file]='Windower'}
                'VanaCore.exe' {
                    # Your own start scripts, and VanaCore.exe with each profile ini (how the CatsEyeXI launcher starts it).
                    $batch=@([IO.Directory]::GetFiles($dir,'VanaCore*.bat')+[IO.Directory]::GetFiles($dir,'VanaCore*.cmd'))
                    foreach($b in $batch){$files[$b]='VanaCore'}
                    $files[$file]='VanaCore'
                }

            }
        }
    }
    foreach($path in ($files.Keys|Sort-Object)){
        $kind=$files[$path]
        try{$names=@(Get-Choices $path)}catch{continue}
        $scripted=@()
        if([IO.Path]::GetFileName($path) -eq 'VanaCore.exe'){
            # A profile ini a start script already passes is listed once, under the script.
            $scripted=@(foreach($b in ($files.Keys|Where-Object {$files[$_] -eq 'VanaCore' -and $_ -match '\.(bat|cmd)$' -and (Split-Path $_) -eq (Split-Path $path)})){try{Get-VanaCoreIni $b ''}catch{}})
        }
        foreach($profile in $names){
            if($kind -eq 'Ashita' -and $profile -match '^example([.-]|$)'){continue}
            if($profile -and $scripted -contains $profile){continue}
            try{$loader=Resolve-Game $path $profile}catch{continue}
            if(!$loader){continue}
            $dir=Split-Path $path
            $name=Split-Path $dir -Leaf
            if($name -match '^(ashita\d*|windower\d*|vanacore|PlayOnlineViewer)$' -and (Split-Path $dir) -ne $HOME){$name=Split-Path (Split-Path $dir) -Leaf}
            $title=if($profile){$profile -replace '\.ini$','' -replace '^vanacore\.(?=.)',''}elseif($kind -eq 'VanaCore'){[IO.Path]::GetFileNameWithoutExtension($path)}else{'Default'}
            if($kind -eq 'Retail'){$name=if($path -match '\\Steam(Apps)?\\'){'Steam'}else{'PlayOnline'}}
            $id=[BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes("$path|$profile".ToLowerInvariant()))).Replace('-','').Substring(0,8)
            $renderer=if($kind -eq 'VanaCore'){try{Get-VanaCoreRenderer $path $profile}catch{'d3d8'}}else{''}
            [pscustomobject]@{Kind=$kind;Path=$path;Profile=$profile;Game=$loader;Name="$name / $title";Label="$kind $title $id";Renderer=$renderer}
        }
    }
}
function Find-Client($kind){
    $script:catalog|Where-Object Kind -eq $kind
}

