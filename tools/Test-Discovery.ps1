param([Parameter(Mandatory)][string]$Package,[Parameter(Mandatory)][string]$NvidiaDir)
$ErrorActionPreference='Stop'
. "$Package\ClaritySetup.ps1" -TestOnly
$base=Join-Path ([IO.Path]::GetTempPath()) ('ClarityDiscovery-'+[guid]::NewGuid())
function Require($condition,$text){if(!$condition){throw $text};"PASS $text"}
function Get-Process {param($Name,$ErrorAction) @()} # fixture only
try {
    foreach($server in 'North','South'){
        $dir="$base\$server\Ashita"
        $null=New-Item "$dir\config\boot","$dir\bootloader" -ItemType Directory -Force
        foreach($file in 'Ashita-cli.exe','bootloader\pol.exe','bootloader\xiloader-3.0.0.exe'){[IO.File]::WriteAllText("$dir\$file",'')}
        @('[ashita.boot]','file = .\bootloader\xiloader-3.0.0.exe')|Set-Content "$dir\config\boot\Player.ini"
        @('[ashita.boot]','file = .\bootloader\missing.exe')|Set-Content "$dir\config\boot\Missing.ini"
    }
    $w="$base\Windower"
    $target="$w\loader"
    $null=New-Item $target -ItemType Directory -Force
    [IO.File]::WriteAllText("$w\Windower.exe",'')
    [IO.File]::WriteAllText("$target\xiloader.exe",'')
    $other='<profile name="Other"><width>800</width><height>600</height><executable>loader\xiloader.exe</executable></profile>'
    ('<settings><profile name="Main"><width>2560</width><height>1440</height><executable>loader\xiloader.exe</executable></profile><profile name="Alts"><width>1280</width><height>720</height><executable>loader\xiloader.exe</executable></profile>'+$other+'</settings>')|Set-Content "$w\settings.xml"
    $items=@(Get-ClientCatalog -Roots @($base))
    Require ($items.Count -eq 5) 'Two servers and three Windower profiles, missing loaders excluded'
    Require (@($items.Label|Sort-Object -Unique).Count -eq 5) 'Identical profile names get distinct shortcuts'
    Require (@($items|Where-Object Game -like '*xiloader-3.0.0.exe').Count -eq 2) 'Both Ashita profiles choose the configured version over pol.exe'
    $argsSetup=@{Target=$target;Windower=$w;LocalRuntimeFolder=$NvidiaDir;SkipGpuCheck=$true}
    if(!(Test-Path -LiteralPath "$Package\payload\windower\dxgi.dll")){
        $before=(Get-FileHash -LiteralPath "$w\settings.xml").Hash
        $blocked=$false
        try{& "$Package\Setup.ps1" @argsSetup -Action Install -MainProfile Main -OffProfile Alts|Out-Null}
        catch{if($_.Exception.Message -notmatch 'Windower installation is paused'){throw};$blocked=$true}
        Require ($blocked -and $before -eq (Get-FileHash -LiteralPath "$w\settings.xml").Hash -and !(Test-Path "$target\dxgi.dll")) 'Paused profile left unchanged'
        return
    }
    $bad=& "$Package\Setup.ps1" @argsSetup -Action Check -MainProfile Absent
    Require ($bad -match 'NEEDED: Choose exactly one') 'Missing main rejected'
    $before=([xml](Get-Content "$w\settings.xml" -Raw)).DocumentElement.OuterXml
    $result=& "$Package\Setup.ps1" @argsSetup -Action Install -MainProfile Main -OffProfile Alts
    Require ($result -match 'Installed. Backup') 'Selected main installed'
    $doc=[xml](Get-Content "$w\settings.xml" -Raw)
    Require ($doc.settings.profile[2].OuterXml -eq $other -and !$doc.settings.profile[1].supersampling -and $doc.settings.profile[0].supersampling) 'Other profiles unchanged'
    $backup=Get-ChildItem -LiteralPath $target -Directory -Filter 'FFXI-Clarity-backup-*'
    & "$Package\Setup.ps1" -Action Restore -Target $target -Backup $backup.FullName|Out-Null
    Require (([xml](Get-Content "$w\settings.xml" -Raw)).DocumentElement.OuterXml -eq $before) 'Original settings restored'
}finally{
    $form.Dispose()
    if((Test-Path -LiteralPath $base) -and (Resolve-Path -LiteralPath $base).Path -eq $base -and (Split-Path $base -Leaf) -match '^ClarityDiscovery-[0-9a-f-]{36}$'){Remove-Item -LiteralPath $base -Recurse -Force}
}
