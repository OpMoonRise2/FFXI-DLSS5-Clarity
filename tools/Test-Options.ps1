param([Parameter(Mandatory)][string]$Package)
$ErrorActionPreference='Stop'
. "$Package\ClaritySetup.ps1" -TestOnly
# Every label and button must be tall and wide enough for its text.
function Find-CutText($parent){
    foreach($c in $parent.Controls){
        if($c -is [Windows.Forms.Label] -and $c.Text){
            $need=[Windows.Forms.TextRenderer]::MeasureText($c.Text,$c.Font,(New-Object Drawing.Size($c.Width,0)),[Windows.Forms.TextFormatFlags]::WordBreak)
            if($need.Height -gt $c.Height -or $need.Width -gt $c.Width){"$($c.Text) ($($need.Width)x$($need.Height) in $($c.Width)x$($c.Height))"}
        }elseif($c -is [Windows.Forms.ButtonBase] -and $c.Text){
            $need=[Windows.Forms.TextRenderer]::MeasureText($c.Text,$c.Font)
            if($need.Width+10 -gt $c.Width){"$($c.Text) ($($need.Width) in $($c.Width))"}
        }
        Find-CutText $c
    }
}
$cut=@(Find-CutText $form)
foreach($gpu in 'NVIDIA GeForce RTX 5090','NVIDIA GeForce RTX 4060',''){
    $import=New-RuntimeDialog (Get-RuntimeSpec @($gpu)) @('nvngx_dlss.dll','nvngx_dlssnr.dll') 'Setup uses these files until you close it.' $false
    $cut+=@(Find-CutText $import);$import.Dispose()
}
$dir=Join-Path ([IO.Path]::GetTempPath()) ('ClarityOptions-'+[guid]::NewGuid())
$null=New-Item -ItemType Directory -Path $dir
try{
    $form.Opacity=0
    $form.ShowInTaskbar=$false
    $form.Show()
    # One CatsEyeXI VanaCore profile and one Windower profile, both installed.
    $null=New-Item -ItemType Directory -Path "$dir\game\FFXI-Clarity-multibox"
    Set-Content "$dir\game\FFXI-Clarity-multibox\ClarityOff.exe" 'x'
    $script:fixture=@(
        [pscustomobject]@{Kind='VanaCore';Path="$dir\game\VanaCore.exe";Profile='vanacore.533a084b8750.ini';Game="$dir\game\VanaCore.exe";Name='catseyexi-client / 533a084b8750'}
        [pscustomobject]@{Kind='Windower';Path="$dir\game\Windower.exe";Profile='Probe';Game="$dir\game\pol.exe";Name='windower4 / Probe'}
    )
    $timer=New-Object Windows.Forms.Timer
    $timer.Interval=100
    $timer.Add_Tick({
        $dialog=[Windows.Forms.Application]::OpenForms|Where-Object Text -like '*|  Options'|Select-Object -First 1
        if(!$dialog){return}
        $timer.Stop()
        $dialog.Opacity=0
        $tabs=$dialog.Controls[0]
        $script:tabNames=@($tabs.TabPages|ForEach-Object Text)
        $script:cut+=@(Find-CutText $dialog)
        $first=$tabs.SelectedTab
        $script:firstCount=$first.Controls['Profiles'].Items.Count
        $script:modes=@($first.Controls|Where-Object {$_ -is [Windows.Forms.RadioButton]}|ForEach-Object Text)
        $first.Controls['Alias'].Text='Probe'
        $script:previewOff=$first.Controls['Preview'].Text
        $first.Controls['EnabledMode'].Checked=$true
        $script:previewOn=$first.Controls['Preview'].Text
        $tabs.SelectedIndex=1
        $tabs.SelectedIndex=0
        $script:names=@($tabs.SelectedTab.Controls['Profiles'].Items)
        $script:alias=$tabs.SelectedTab.Controls['Alias'].Text
        $script:aliasOk=(!$tabs.SelectedTab.Controls['Profiles'].Enabled) -or ($alias -eq (Get-ProfileTitle $tabs.SelectedTab.Controls['Profiles'].Tag[0].Profile))
        $realCatalog=${function:Get-ClientCatalog}
        ${function:script:Get-ClientCatalog}={$script:fixture}
        $tabs.SelectedIndex=1
        $tabs.SelectedIndex=0
        $script:shown=@($tabs.SelectedTab.Controls['Profiles'].Items)
        $script:fixture=@($script:fixture[0])
        $tabs.SelectedIndex=1
        $tabs.SelectedIndex=0
        $script:onlyVana=@($tabs.SelectedTab.Controls['Profiles'].Items)+$tabs.SelectedTab.Controls['Profiles'].Enabled
        ${function:script:Get-ClientCatalog}=$realCatalog
        $tabs.SelectedIndex=2
        $list=$tabs.SelectedTab.Controls['Backups']
        $script:count=$list.Items.Count
        if($count){$list.SelectedIndex=0;$script:location=$tabs.SelectedTab.Controls['Location'].Text}
        $dialog.AcceptButton.PerformClick()
    })
    $timer.Start()
    ($form.Controls|Where-Object Text -eq 'Options').PerformClick()
    if(($tabNames -join ',') -ne 'Shortcuts,NVIDIA files,Restore'){throw "Options failed: $($tabNames -join ',')"}
    "PASS Options opened with Shortcuts, NVIDIA files and Restore (no account-count question)"
    if($cut.Count){throw "Text does not fit: $($cut -join ' || ')"}
    'PASS all Setup, Options and NVIDIA file text fits'
    if(!$firstCount){throw 'Shortcuts opened with an empty profile list'}
    'PASS profile list filled when Options opens'
    if($modes.Count -ne 2 -or !($modes -match '^Clarity ON  \(') -or !($modes -match '^Clarity OFF  \(')){throw "ON and OFF labels do not match: $($modes -join ' | ')"}
    if($previewOff -notlike '*Clarity Probe - OFF' -or $previewOn -notlike '*Clarity Probe - ON'){throw "Preview: $previewOff | $previewOn"}
    'PASS ON and OFF are labeled the same way and the name preview follows them'
    if(!$aliasOk){throw "Shortcut name not prefilled: $alias"}
    "PASS shortcut name prefilled from the profile ($alias)"
    if($names -match 'example.*|\.ini$'){throw 'Profile list exposes templates or extensions'}
    "PASS $($names.Count) named profile choices"
    if($shown.Count -ne 1 -or $shown[0] -notlike 'Windower*Probe'){throw "Shortcuts list shows a VanaCore profile: $($shown -join ' | ')"}
    if($onlyVana[0] -notlike 'Start VanaCore*' -or $onlyVana[-1]){throw "VanaCore-only list: $($onlyVana -join ' | ')"}
    'PASS VanaCore profiles stay off the Shortcuts list'
    if($count -and !(Test-Path -LiteralPath $location)){throw 'Backup location failed'}
    "PASS $count backups discovered without restoring"
    foreach($name in 'Healer','Tank','Support','Crafter','Merchant'){
        $dest=New-GameLink $dir $dir "$dir\Ashita-cli.exe" 'Player.ini' $true $name -NoReplace
        if(!(Test-Path -LiteralPath $dest)){throw 'Missing shortcut'}
    }
    $blocked=$false
    try{New-GameLink $dir $dir "$dir\Ashita-cli.exe" 'Other.ini' $true 'Tank' -NoReplace}catch{$blocked=$true}
    if(!$blocked -or @(Get-ChildItem -LiteralPath $dir -Filter '*.lnk').Count -ne 5){throw 'Duplicate handling failed'}
    'PASS five distinct OFF shortcuts and duplicate protection'
}finally{
    $timer.Dispose()
    $form.Dispose()
    if((Resolve-Path -LiteralPath $dir).Path -eq $dir -and (Split-Path $dir -Leaf) -match '^ClarityOptions-[a-f0-9-]{36}$'){Remove-Item -LiteralPath $dir -Recurse -Force}
}
