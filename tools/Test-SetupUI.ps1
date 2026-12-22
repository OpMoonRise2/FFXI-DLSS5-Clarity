param([string]$Package)
$ErrorActionPreference='Stop'
$testRoot=Join-Path $env:TEMP ("Clarity UI "+[guid]::NewGuid())
$null=New-Item -ItemType Directory -Path "$testRoot\config\boot"
# TEMP can be an 8.3 path (C:\Users\RUNNER~1 on GitHub runners); shortcuts report the long form, so use it here too.
Add-Type -Namespace Clarity -Name LongPath -MemberDefinition '[DllImport("kernel32.dll",CharSet=CharSet.Unicode)] public static extern uint GetLongPathName(string s,System.Text.StringBuilder b,uint n);'
$longPath=New-Object Text.StringBuilder 1024
if([Clarity.LongPath]::GetLongPathName($testRoot,$longPath,1024)){$testRoot=$longPath.ToString()}
try {
    . "$Package\ClaritySetup.ps1" -TestOnly
    $form.Show()
    $form.Hide()
    foreach($file in 'Windower.exe','Ashita-cli.exe','config\boot\One test.ini','VanaCore.exe','xiloader.exe'){
        [IO.File]::WriteAllText("$testRoot\$file",'')
    }
    '<settings><profile name=""/><profile name="Main"/><profile name="Alts"/></settings>' | Set-Content "$testRoot\settings.xml"
    @('[ashita.boot]','file = .\xiloader.exe')|Set-Content "$testRoot\config\boot\One test.ini"
    Copy-Item "$Package\payload\FFXI-Clarity-multibox" $testRoot -Recurse
    $shell=New-Object -ComObject WScript.Shell
    foreach($app in 'Windower.exe','Ashita-cli.exe','VanaCore.exe'){
        Select-Client "$testRoot\$app"
        if($app -eq 'Windower.exe' -and $on.Text -ne 'Main'){throw 'Windower choices'}
        if($app -eq 'Ashita-cli.exe' -and $on.Text -ne 'One test.ini'){throw 'Ashita choice'}
        foreach($disabled in $true,$false){
            $profile=if($disabled -and $app -eq 'Windower.exe'){'Alts'}else{$profiles[$on.SelectedIndex]}
            $lnk=New-GameLink $testRoot $testRoot $client.Text $profile $disabled 'Example'
            $saved=$shell.CreateShortcut($lnk)
            if($disabled -and ($saved.TargetPath -notlike '*\ClarityOff.exe' -or $saved.Arguments -ne ('--off "'+$client.Text+'" "'+$profile+'"'))){throw "Wrong off link $app"}
            if(!$disabled -and $saved.TargetPath -ne $client.Text){throw 'Wrong ON target'}
            "PASS $app $disabled $($saved.Arguments)"
        }
    }
    $bat="$testRoot\probe launcher.bat"
    '@set RESHADE_ > result.txt'|Set-Content $bat -Encoding ASCII
    $link=New-GameLink $testRoot $testRoot $bat '' $true 'Probe'
    $saved=$shell.CreateShortcut($link)
    $p=Start-Process -FilePath $saved.TargetPath -ArgumentList $saved.Arguments -WindowStyle Hidden -Wait -PassThru
    # ClarityOff.exe exits as soon as it has started its child: wait for the child to finish writing.
    $result=@();$until=(Get-Date).AddSeconds(20)
    while(@($result).Count -lt 3 -and (Get-Date) -lt $until){Start-Sleep -Milliseconds 200;$result=@(Get-Content "$testRoot\result.txt" -ErrorAction SilentlyContinue)}
    if($result -notcontains "RESHADE_BASE_PATH_OVERRIDE=$testRoot\FFXI-Clarity-multibox\off" -or $result -notcontains 'RESHADE_DISABLE_INPUT_HOOK=1' -or $result -notcontains 'RESHADE_DISABLE_NETWORK_HOOK=1'){throw 'Override missing'}
    'PASS child received all three overrides'
    '<settings><profile name=""><executable>xiloader.exe</executable><width>1280</width><height>720</height></profile></settings>' | Set-Content "$testRoot\settings.xml"
    Select-Client "$testRoot\Windower.exe"
    if($on.SelectedIndex -ne 0 -or $game.Text -ne "$testRoot\xiloader.exe"){throw 'Default profile detection failed'}
    Run-Setup Check
    if($log.Text -notmatch 'FFXI Clarity portable preflight'){throw $log.Text}
    'PASS default profile and preflight'
    $lnk=New-GameLink $testRoot $testRoot "$testRoot\Windower.exe" 'Main' $false 'Main' -WindowerMain
    $saved=$shell.CreateShortcut($lnk)
    if([IO.Path]::GetFileName($lnk) -ne 'Clarity Main - ON.lnk' -or $saved.TargetPath -ne "$testRoot\FFXI-Clarity-multibox\ClarityOff.exe" -or $saved.Arguments -ne ('--main "'+"$testRoot\Windower.exe"+'" "Main"')){throw "Wrong Windower main link $($saved.Arguments)"}
    $again=New-GameLink $testRoot $testRoot "$testRoot\Windower.exe" 'Main' $false 'Main' -WindowerMain
    if($again -ne $lnk){throw 'Windower main link not reusable on reinstall'}
    # An update from 1.3.6 replaces its "- Windower" shortcut; a stranger's shortcut with that name stays.
    $old=$shell.CreateShortcut("$testRoot\Clarity Main - Windower.lnk");$old.TargetPath=$saved.TargetPath;$old.Arguments=$saved.Arguments;$old.WorkingDirectory=$testRoot;$old.Description='Clarity Windower  Main';$old.Save()
    $null=New-GameLink $testRoot $testRoot "$testRoot\Windower.exe" 'Main' $false 'Main' -WindowerMain
    if(Test-Path -LiteralPath "$testRoot\Clarity Main - Windower.lnk"){throw '1.3.6 shortcut left behind'}
    $old=$shell.CreateShortcut("$testRoot\Clarity Main - Windower.lnk");$old.TargetPath="$testRoot\Windower.exe";$old.Save()
    $null=New-GameLink $testRoot $testRoot "$testRoot\Windower.exe" 'Main' $false 'Main' -WindowerMain
    if(!(Test-Path -LiteralPath "$testRoot\Clarity Main - Windower.lnk")){throw 'Deleted a shortcut Clarity did not make'}
    Remove-Item -LiteralPath "$testRoot\Clarity Main - Windower.lnk"
    # Another launcher's main already has the short name: keep it and use the longer name.
    $null=New-Item -ItemType Directory -Path "$testRoot\taken","$testRoot\taken-links"
    [IO.File]::WriteAllText("$testRoot\taken\Ashita-cli.exe",'')
    $first=New-GameLink "$testRoot\taken-links" $testRoot "$testRoot\taken\Ashita-cli.exe" 'Main' $false 'Main' -NoReplace
    $second=New-GameLink "$testRoot\taken-links" $testRoot "$testRoot\Windower.exe" 'Main' $false 'Main' -WindowerMain
    if((Split-Path $second -Leaf) -ne 'Clarity Main - Windower - ON.lnk' -or $shell.CreateShortcut($first).TargetPath -ne "$testRoot\taken\Ashita-cli.exe"){throw "Shared name: $second"}
    'PASS main shortcut is named ON, replaces the 1.3.6 one, and leaves other shortcuts alone'
    Remove-Item -LiteralPath $lnk
    $said=@(Add-WindowerLinks $testRoot $testRoot "$testRoot\Windower.exe" @('Main') @('Alts'))
    $off=$shell.CreateShortcut("$testRoot\Clarity Alts - OFF.lnk")
    if(!(Test-Path -LiteralPath $lnk) -or $off.Arguments -ne ('--off "'+"$testRoot\Windower.exe"+'" "Alts"') -or ($said -join ' ') -notmatch 'Clarity Main - ON.*Clarity Alts - OFF' -or $said -match 'WARNING'){throw "Install.cmd links: $said"}
    if((Get-MainStart 'Main') -notmatch 'Clarity Main - ON'){throw 'Main start text'}
    Remove-Item -LiteralPath $lnk,"$testRoot\Clarity Alts - OFF.lnk"
    'PASS Install.cmd makes the same main and OFF shortcuts'
    'PASS Windower main link starts ClarityOff.exe --main and is replaced on reinstall'
    # VanaCore: Setup hands the picked profile to the installer, which reads the game folder and 3D size from it.
    # A runner without an RTX card stops at the NEEDED lines, so this looks for the ones the profile causes.
    $null=New-Item -ItemType Directory -Path "$testRoot\Game"
    [IO.File]::WriteAllText("$testRoot\Game\FFXiMain.dll",'')
    @('[client]','ffxi=Game','[graphics]','renderer=d3d8','[ffxi]','resolution.background=auto')|Set-Content "$testRoot\vanacore.one.ini"
    @('[client]','ffxi=Game','[graphics]','renderer=d3d12')|Set-Content "$testRoot\vanacore.two.ini"
    Select-Client "$testRoot\VanaCore.exe" 'vanacore.one.ini'
    Run-Setup Check
    if($log.Text -notmatch "NEEDED: This VanaCore profile's background resolution is 'auto'" -or $log.Text -match 'FFXiMain.dll\) of this'){throw $log.Text}
    if((Add-OffShortcuts $testRoot 'vanacore.one.ini') -notmatch 'Options > Restore'){throw 'VanaCore start text'}
    Select-Client "$testRoot\VanaCore.exe" 'vanacore.two.ini'
    $said='';try{Run-Setup Check}catch{$said=$_.Exception.Message}
    if($said -notmatch 'renderer=d3d12'){throw 'DX12 profile not refused'}
    Remove-Item "$testRoot\vanacore.one.ini","$testRoot\vanacore.two.ini"
    'PASS VanaCore profile: DX8 checked with its own game folder, DX12 refused'
    # Multibox: after installing on Main, Setup offers one OFF desktop shortcut per other profile on the same game.
    '<settings><profile name="Main"><executable>xiloader.exe</executable></profile><profile name="Alts"><executable>xiloader.exe</executable></profile><profile name="Healer"><executable>xiloader.exe</executable></profile><profile name="Elsewhere"><executable>other\xiloader.exe</executable></profile></settings>' | Set-Content "$testRoot\settings.xml"
    $script:desktopFolder="$testRoot\desk"
    $null=New-Item -ItemType Directory -Path $desktopFolder
    Select-Client "$testRoot\Windower.exe"
    if($on.Text -ne 'Main' -or $game.Text -ne "$testRoot\xiloader.exe"){throw 'Main not chosen'}
    if((@(Get-OtherProfiles 'Main') -join ',') -ne 'Alts,Healer'){throw "Other profiles: $(@(Get-OtherProfiles 'Main') -join ',')"}
    function Confirm-Setup($text){$script:asked++;'No'}
    $script:asked=0
    $msg=Add-OffShortcuts $testRoot 'Main'
    if($asked -ne 1 -or @(Get-ChildItem $desktopFolder).Count){throw "No answer created links: $msg"}
    'PASS answering No adds nothing'
    function Confirm-Setup($text){$script:asked++;'Yes'}
    $msg=Add-OffShortcuts $testRoot 'Main'
    $links=@(Get-ChildItem $desktopFolder -Filter *.lnk|ForEach-Object Name|Sort-Object)
    if(($links -join ',') -ne 'Clarity Alts - OFF.lnk,Clarity Healer - OFF.lnk'){throw "Links: $($links -join ',')"}
    $saved=$shell.CreateShortcut("$desktopFolder\Clarity Alts - OFF.lnk")
    if($saved.TargetPath -ne "$testRoot\FFXI-Clarity-multibox\ClarityOff.exe" -or $saved.Arguments -ne ('--off "'+"$testRoot\Windower.exe"+'" "Alts"')){throw "Wrong multibox link $($saved.Arguments)"}
    "PASS Yes adds Clarity Alts - OFF and Clarity Healer - OFF ($msg)"
    $msg=Add-OffShortcuts $testRoot 'Main'
    if($asked -ne 2 -or @(Get-ChildItem $desktopFolder).Count -ne 2){throw 'Reinstall asked again or duplicated links'}
    "PASS reinstall does not ask again ($msg)"
    Remove-Item "$desktopFolder\*.lnk"
    '[INSTALL]','BasePath=C:\x'|Set-Content "$testRoot\ReShade.ini"
    $msg=Add-OffShortcuts $testRoot 'Main'
    if($asked -ne 2 -or @(Get-ChildItem $desktopFolder).Count -or $msg -notmatch 'BasePath'){throw 'BasePath not caught'}
    Remove-Item "$testRoot\ReShade.ini"
    'PASS BasePath in ReShade.ini blocks OFF shortcuts with a reason'
    '<settings><profile name="Main"><executable>xiloader.exe</executable></profile></settings>' | Set-Content "$testRoot\settings.xml"
    Select-Client "$testRoot\Windower.exe"
    $msg=Add-OffShortcuts $testRoot 'Main'
    if($asked -ne 2 -or $msg -notmatch 'Options > Shortcuts'){throw 'Single profile asked'}
    'PASS single profile: no question, points to Options > Shortcuts'
} finally {
    if($form){$form.Dispose()}
    if((Resolve-Path $testRoot).Path -eq (Join-Path $env:TEMP (Split-Path $testRoot -Leaf)) -and (Split-Path $testRoot -Leaf) -match '^Clarity UI [a-f0-9-]{36}$'){Remove-Item -LiteralPath $testRoot -Recurse -Force}
}


