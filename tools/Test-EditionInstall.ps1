param([Parameter(Mandatory)][string]$Package,[Parameter(Mandatory)][string]$NvidiaDir)
$ErrorActionPreference='Stop'
$lab=Join-Path $env:TEMP ('ClarityEditions-'+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory $lab
. "$Package\ClaritySetup.ps1" -TestOnly
function Get-CimInstance {param($ClassName,$ErrorAction) [pscustomobject]@{Name='NVIDIA GeForce RTX 4080'}}
function Get-Process {param($Name,$ErrorAction) @()}
function Get-ItemProperty {
    param($Path,$ErrorAction)
    if($Path -like '*\InstallFolder'){[pscustomobject]@{'1000'="$lab\Retail\PlayOnlineViewer";'0001'="$lab\Retail\FINAL FANTASY XI"}}
    elseif($Path -like '*\FinalFantasyXI'){[pscustomobject]@{'0001'=1920;'0002'=1080;'0003'=3072;'0004'=1728}}
}
function New-GameLink {
    param($folder,$root,$file,$profile,$disabled,$label,[switch]$NoReplace,[switch]$WindowerMain)
    if(!$WindowerMain -or $disabled -or $profile -ne 'Main' -or [IO.Path]::GetFileName($file) -ne 'Windower.exe'){throw 'Unexpected shortcut'}
    $script:mainLinks++
    "$folder\Clarity $label - Windower.lnk"
}
function Confirm-Setup($text){$script:offAsked++;'No'}
function Request-RuntimeFiles($Owner,$Spec,$Names,$Target,$Installing){
    $script:asked++
    if($Names.Count -ne 2){throw 'Fixture did not start clean'}
    $selection=@{Spec=$Spec;Selected=@{}}
    Add-RuntimeSelection $selection @("$NvidiaDir\nvngx_dlss.dll","$NvidiaDir\nvngx_dlssnr.dll")
    return $selection.Selected
}
function Make-Placeholder($p){[IO.Directory]::CreateDirectory((Split-Path $p))|Out-Null;[IO.File]::WriteAllText($p,'')}
# Mark the package's launcher as downloaded, as Explorer does when it extracts the release zip.
$launcherSource="$Package\payload\FFXI-Clarity-multibox\ClarityOff.exe"
Set-Content -LiteralPath $launcherSource -Stream Zone.Identifier -Value "[ZoneTransfer]`r`nZoneId=3`r`n"
try{
    foreach($edition in 'Retail','Ashita','PhoenixXI','HorizonXI','VanaCore','VanaCore-LSB','Windower'){
        $dir=Join-Path $lab $edition
        $script:asked=0
        $profile=''
        $script:catalog=@()
        switch($edition){
            Retail {
                $exe="$dir\PlayOnlineViewer\pol.exe";$loader=$exe
                Make-Placeholder "$dir\FINAL FANTASY XI\FFXiMain.dll"
            }
            Windower {
                $exe="$dir\Windower.exe";$profile='Main';$loader="$dir\loader\xiloader.exe"
                Make-Placeholder $exe
                '<?xml version="1.1" encoding="utf-8"?><settings><profile name="Main"><width>1920</width><height>1080</height><executable>loader\xiloader.exe</executable></profile><profile name="Alt"><width>1280</width><height>720</height><executable>loader\xiloader.exe</executable></profile></settings>' |Set-Content "$dir\settings.xml"
            }
            VanaCore {
                $exe="$dir\VanaCore.exe";$loader=$exe;$profile='vanacore.direct.ini'
                Make-Placeholder $exe
                foreach($renderer in 'd3d9','d3d11','d3d12'){
                    '[graphics]',"renderer=$renderer"|Set-Content "$dir\$profile"
                    Select-Client $exe $profile
                    $blocked=$false
                    try{Run-Setup Install -Quick}catch{if($_.Exception.Message -notmatch "renderer=$renderer"){throw};$blocked=$true}
                    if(!$blocked -or $script:asked -or (Test-Path "$dir\dxgi.dll")){throw "Unsafe $renderer install"}
                    "PASS VanaCore $renderer refused before import"
                }
                '[graphics]','renderer=d3d8'|Set-Content "$dir\$profile"
            }
            'VanaCore-LSB' {
                $exe="$dir\VanaCore-LSB.cmd";$loader="$dir\xiloader-3.0.0.exe"
                Make-Placeholder "$dir\VanaCore.exe"
                '[client]','bootloader=xiloader-3.0.0.exe','[graphics]','renderer=d3d8'|Set-Content "$dir\vanacore.lsb.ini"
                '@VanaCore.exe --ini vanacore.lsb.ini'|Set-Content $exe -Encoding ASCII
            }
            default {
                $exe="$dir\Ashita-cli.exe";$profile='Main.ini'
                $file=switch($edition){PhoenixXI {'phoenix-loader.exe'};HorizonXI {'horizon-loader.exe'};default {'xiloader-3.0.0.exe'}}
                $loader="$dir\bootloader\$file"
                Make-Placeholder $exe
                Make-Placeholder "$dir\config\boot\$profile"
                '[ashita.boot]',"file=.\bootloader\$file"|Set-Content "$dir\config\boot\$profile"
            }
        }
        Make-Placeholder $loader
        Select-Client $exe $profile
        if($game.Text -ne $loader){throw "$edition resolved to $($game.Text)"}
        $dest=Split-Path $loader
        $script:mainLinks=0;$script:offAsked=0
        Run-Setup Install -Quick
        if($summary.Text -ne 'Clarity installed' -or $script:asked -ne 1){throw "$edition $($log.Text)"}
        foreach($file in 'nvngx_dlss.dll','nvngx_dlssnr.dll'){
            if((Get-FileHash "$dest\host64\$file").Hash -ne (Get-FileHash "$NvidiaDir\$file").Hash){throw "$edition runtime mismatch"}
        }
        if((Get-FileHash "$dest\dxgi.dll").Hash -ne (Get-FileHash "$Package\payload\dxgi.dll").Hash){throw "$edition wrapper mismatch"}
        if($edition -eq 'Retail' -and !(Test-Path "$dir\FINAL FANTASY XI\d3d8.dll")){throw 'Missing Retail d3d8'}
        if(Get-Item -LiteralPath "$dest\FFXI-Clarity-multibox\ClarityOff.exe" -Stream Zone.Identifier -ErrorAction SilentlyContinue){throw "$edition installed launcher still marked as downloaded"}
        if($edition -eq 'Windower'){
            $xml=[xml]((Get-Content "$dir\settings.xml" -Raw) -replace '^<\?xml[^>]*\?>','')
            if($script:mainLinks -ne 1 -or $script:offAsked -ne 1 -or $how.Text -notmatch 'Clarity Main - Windower'){throw "Windower main shortcut not made: $($how.Text)"}
            if(!$xml.settings.profile[0].supersampling -or $xml.settings.profile[1].supersampling){throw 'Windower main/alt settings wrong'}
            'PASS Windower main gets the stock ReShade, its settings and a Clarity Main - Windower shortcut; alt offered OFF'
        }
        $backup=Get-ChildItem $dest -Directory -Filter 'FFXI-Clarity-backup-*'
        & "$Package\Setup.ps1" -Action Restore -Target $dest -Backup $backup.FullName|Out-Null
        if((Test-Path "$dest\dxgi.dll") -or (Test-Path "$dest\host64\nvngx_dlss.dll") -or (Test-Path "$dir\FINAL FANTASY XI\d3d8.dll")){throw "$edition restore failed"}
        "PASS $edition selection, offline import, stock wrapper, unmarked launcher and restore"
    }
}finally{
    Remove-Item -LiteralPath $launcherSource -Stream Zone.Identifier -ErrorAction SilentlyContinue
    $form.Dispose()
    if((Resolve-Path -LiteralPath $lab).Path -eq $lab -and (Split-Path $lab -Parent) -eq $env:TEMP.TrimEnd('\') -and (Split-Path $lab -Leaf) -match '^ClarityEditions-[a-f0-9]{32}$'){Remove-Item -LiteralPath $lab -Recurse -Force}
}
