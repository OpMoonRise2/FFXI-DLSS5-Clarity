param([string]$Package)
$ErrorActionPreference='Stop'
$testRoot=Join-Path $env:TEMP ("Clarity UI "+[guid]::NewGuid())
$null=New-Item -ItemType Directory -Path "$testRoot\config\boot"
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
        if($app -eq 'Windower.exe' -and ($on.Text -ne 'Main' -or $off.Text -ne 'Alts')){throw 'Windower choices'}
        if($app -eq 'Ashita-cli.exe' -and $on.Text -ne 'One test.ini'){throw 'Ashita choice'}
        foreach($disabled in $true,$false){
            $profile=if($disabled){$profiles[$off.SelectedIndex]}else{$profiles[$on.SelectedIndex]}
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
    $result=Get-Content "$testRoot\result.txt"
    if($result -notcontains "RESHADE_BASE_PATH_OVERRIDE=$testRoot\FFXI-Clarity-multibox\off" -or $result -notcontains 'RESHADE_DISABLE_INPUT_HOOK=1' -or $result -notcontains 'RESHADE_DISABLE_NETWORK_HOOK=1'){throw 'Override missing'}
    'PASS child received all three overrides'
    '<settings><profile name=""><executable>xiloader.exe</executable><width>1280</width><height>720</height></profile></settings>' | Set-Content "$testRoot\settings.xml"
    Select-Client "$testRoot\Windower.exe"
    if($on.SelectedIndex -ne 0 -or $off.SelectedIndex -ne 0 -or $game.Text -ne "$testRoot\xiloader.exe"){throw 'Default profile detection failed'}
    Run-Setup Check
    if($log.Text -notmatch 'FFXI Clarity portable preflight'){throw $log.Text}
    'PASS default profile and preflight'
} finally {
    if($form){$form.Dispose()}
    if((Resolve-Path $testRoot).Path -eq (Join-Path $env:TEMP (Split-Path $testRoot -Leaf)) -and (Split-Path $testRoot -Leaf) -match '^Clarity UI [a-f0-9-]{36}$'){Remove-Item -LiteralPath $testRoot -Recurse -Force}
}


