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
            $doc=New-Object Xml.XmlDocument
            $doc.XmlResolver=$null
            $doc.Load("$dir\settings.xml")
            $n=@($doc.SelectNodes('/settings/profile')|Where-Object {$_.GetAttribute('name') -eq $profile})
            if($n.Count -ne 1){return}
            $e=$n[0].SelectSingleNode('executable')
            if($e){$value=$e.InnerText.Trim()}
            if($value -eq 'pol.exe' -and !(Test-Path -LiteralPath "$dir\pol.exe")){$value=''}
        }
        'pol.exe' {return $path}
        default {
            if($path -match '\.(bat|cmd)$'){
                $cfg=@([regex]::Matches([IO.File]::ReadAllText($path),'(?i)\bvanacore[\w.-]*\.ini\b')|ForEach-Object Value|Sort-Object -Unique)
                if($cfg.Count -eq 1 -and (Test-Path -LiteralPath "$dir\$($cfg[0])")){
                    foreach($line in [IO.File]::ReadAllLines("$dir\$($cfg[0])")){
                        if($line -match '^\s*bootloader\s*=\s*(.+)$'){$value=$Matches[1].Trim().Trim('"');break}
                    }
                }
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
    if($on.SelectedIndex -lt 0 -or $off.SelectedIndex -lt 0){return}
    $path=Resolve-Game $client.Text $profiles[$on.SelectedIndex]
    if(!$path){$log.Text='This profile has no working game path. Choose another saved profile or repair it in the launcher.';return}
    if($multi.Checked){
        $other=Resolve-Game $client.Text $profiles[$off.SelectedIndex]
        if(!$other -or (Split-Path $path) -ne (Split-Path $other)){
            $log.Text='These profiles need separate installations. Choose two profiles in the same game folder.';return
        }
    }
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
                    $batch=@([IO.Directory]::GetFiles($dir,'VanaCore*.bat')+[IO.Directory]::GetFiles($dir,'VanaCore*.cmd'))
                    foreach($b in $batch){$files[$b]='VanaCore'}
                    if(!$batch.Count){$files[$file]='VanaCore'}
                }

            }
        }
    }
    foreach($path in ($files.Keys|Sort-Object)){
        $kind=$files[$path]
        try{$names=@(Get-Choices $path)}catch{continue}
        foreach($profile in $names){
            if($kind -eq 'Ashita' -and $profile -match '^example([.-]|$)'){continue}
            try{$loader=Resolve-Game $path $profile}catch{continue}
            if(!$loader){continue}
            $dir=Split-Path $path
            $name=Split-Path $dir -Leaf
            if($name -match '^(ashita\d*|windower\d*|vanacore|PlayOnlineViewer)$' -and (Split-Path $dir) -ne $HOME){$name=Split-Path (Split-Path $dir) -Leaf}
            $title=if($profile){$profile -replace '\.ini$',''}elseif($kind -eq 'VanaCore'){[IO.Path]::GetFileNameWithoutExtension($path)}else{'Default'}
            if($kind -eq 'Retail'){$name=if($path -match '\\Steam(Apps)?\\'){'Steam'}else{'PlayOnline'}}
            $id=[BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes("$path|$profile".ToLowerInvariant()))).Replace('-','').Substring(0,8)
            [pscustomobject]@{Kind=$kind;Path=$path;Profile=$profile;Game=$loader;Name="$name / $title";Label="$kind $title $id"}
        }
    }
}
function Find-Client($kind){
    $script:catalog|Where-Object Kind -eq $kind
}

