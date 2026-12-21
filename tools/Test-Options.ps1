param([Parameter(Mandatory)][string]$Package)
$ErrorActionPreference='Stop'
. "$Package\ClaritySetup.ps1" -TestOnly
$dir=Join-Path ([IO.Path]::GetTempPath()) ('ClarityOptions-'+[guid]::NewGuid())
$null=New-Item -ItemType Directory -Path $dir
try{
    $form.Opacity=0
    $form.ShowInTaskbar=$false
    $form.Show()
    $timer=New-Object Windows.Forms.Timer
    $timer.Interval=100
    $timer.Add_Tick({
        $dialog=[Windows.Forms.Application]::OpenForms|Where-Object Text -like '*|  Options'|Select-Object -First 1
        if(!$dialog){return}
        $timer.Stop()
        $dialog.Opacity=0
        $tabs=$dialog.Controls[0]
        $script:tabNames=@($tabs.TabPages|ForEach-Object Text)
        $tabs.SelectedIndex=1
        $tabs.SelectedIndex=0
        $script:names=@($tabs.SelectedTab.Controls['Profiles'].Items)
        $script:alias=$tabs.SelectedTab.Controls['Alias'].Text
        $script:aliasOk=(!$tabs.SelectedTab.Controls['Profiles'].Enabled) -or ($alias -eq (Get-ProfileTitle $tabs.SelectedTab.Controls['Profiles'].Tag[0].Profile))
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
    if(!$aliasOk){throw "Shortcut name not prefilled: $alias"}
    "PASS shortcut name prefilled from the profile ($alias)"
    if($names -match 'example.*|\.ini$'){throw 'Profile list exposes templates or extensions'}
    "PASS $($names.Count) named profile choices"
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
