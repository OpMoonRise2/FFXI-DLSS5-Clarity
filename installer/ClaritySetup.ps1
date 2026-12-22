param([switch]$TestOnly)
$ErrorActionPreference='Stop'
. "$PSScriptRoot\Detection.ps1"
. "$PSScriptRoot\Shortcuts.ps1"
. "$PSScriptRoot\Options.ps1"
. "$PSScriptRoot\Runtime.ps1"
$script:runtimeChoices=@{}
Add-Type -AssemblyName System.Windows.Forms,System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()
# Get-Choices (the saved profiles of a launcher) is in Detection.ps1.
# New-GameLink (desktop shortcuts) is in Shortcuts.ps1.
# Multibox: after installing on the main profile, offer one OFF desktop shortcut for every other saved profile
# that starts the same game. Those windows then run without Clarity. Names do not matter (Main/Alts is only an example).
$script:desktopFolder=[Environment]::GetFolderPath('DesktopDirectory')
function Confirm-Setup($text){[Windows.Forms.MessageBox]::Show($text,'Clarity','YesNo','Question','Button2')}
function Get-ProfileTitle($p){if($p){$p -replace '\.ini$',''}else{'Default'}}
function Test-OffBlocked($root){
    $ini=Join-Path $root 'ReShade.ini'
    [IO.File]::Exists($ini) -and ([IO.File]::ReadAllText($ini) -match '(?im)^\s*BasePath\s*=')
}
function Get-OtherProfiles($main){
    foreach($p in $profiles){
        if($client.Text -like '*\VanaCore.exe'){return}
        if($p -eq $main -or ($client.Text -like '*\Ashita-cli.exe' -and $p -match '^example([.-]|$)')){continue}
        try{if((Resolve-Game $client.Text $p) -eq $game.Text){$p}}catch{continue}
    }
}
# How the main is started: Windower mains only keep their keys right through their own shortcut.
function Get-MainStart($main){
    if($client.Text -like '*\Windower.exe'){return "Start your main with Clarity $(Get-ProfileTitle $main) - ON."}
    'Start your main as usual.'
}
function Add-OffShortcuts($root,$main){
    if($client.Text -match '\\VanaCore[^\\]*$'){return 'Start the game from your launcher as usual. Before you switch the renderer back, remove Clarity in Options > Restore.'}
    $others=@(Get-OtherProfiles $main)
    if(!$others.Count){return 'If you play more than one account on this profile, go to Options > Shortcuts and make a Clarity OFF shortcut for the others.'}
    if(![IO.File]::Exists("$root\FFXI-Clarity-multibox\ClarityOff.exe")){return 'To make Clarity OFF shortcuts for your other accounts, go to Options > Shortcuts.'}
    if(Test-OffBlocked $root){return 'Your ReShade.ini sets [INSTALL] BasePath, so OFF shortcuts can''t turn Clarity off. Delete that line, then go to Options > Shortcuts.'}
    $todo=@($others|Where-Object {![IO.File]::Exists((Join-Path $script:desktopFolder ((('Clarity '+(Get-ProfileTitle $_)+' - OFF') -replace '[\\/:*?"<>|]','_')+'.lnk')))})
    $names=@($others|ForEach-Object {'Clarity '+(Get-ProfileTitle $_)+' - OFF'})
    if(!$todo.Count){return "Start your other accounts from the desktop with $($names -join ', ')."}
    $list=@($todo|ForEach-Object {Get-ProfileTitle $_}) -join ', '
    if((Confirm-Setup "Do you play more than one account?`r`n`r`nSetup can make a desktop shortcut that starts $list with Clarity off. Use it for all your other accounts. $(Get-MainStart $main)`r`n`r`nMake the shortcut?") -ne 'Yes'){return 'No shortcut was made. You can make one later in Options > Shortcuts.'}
    foreach($p in $todo){$null=New-GameLink $script:desktopFolder $root $client.Text $p $true (Get-ProfileTitle $p) -NoReplace}
    "Start your other accounts from the desktop with $($names -join ', ')."
}
$form=New-Object Windows.Forms.Form
$form.Icon=[Drawing.Icon]::new("$PSScriptRoot\Artwork\Clarity.ico")
$form.Text='Clarity  |  Final Fantasy XI'
$form.Font=New-Object Drawing.Font('Segoe UI',10)
$form.ClientSize=New-Object Drawing.Size(760,780)
$form.StartPosition='CenterScreen'
$form.FormBorderStyle='FixedSingle'
$form.MaximizeBox=$false
$form.BackColor=[Drawing.Color]::White
function Widget($type,$caption,$x,$y,$width,$height=30){
    $c=New-Object "Windows.Forms.$type"
    $c.SetBounds($x,$y,$width,$height)
    $c.Text=$caption
    $form.Controls.Add($c)
    $c
}
function ActionButton($caption,$x,$y,$width,$action){
    $b=Widget Button $caption $x $y $width 36
    $b.FlatStyle='Flat'
    $b.BackColor=[Drawing.Color]::FromArgb(21,65,91)
    $b.ForeColor=[Drawing.Color]::White
    $b.Tag=$action
    $b.Add_Click({
        $form.UseWaitCursor=($this.Text -ne 'Options')
        try { & $this.Tag } catch {$summary.Text="Something went wrong";$how.Text=$_.Exception.Message;$log.AppendText("`r`n"+$_.Exception.Message+"`r`n");[void][Windows.Forms.MessageBox]::Show($_.Exception.Message,'Clarity')}
        finally {$form.UseWaitCursor=$false}
    })
}
function Select-Client($path,$preferred){
    $on.Items.Clear()
    $client.Text=$path
    $game.Clear()
    $script:profiles=@(Get-Choices $path)
    foreach($p in $profiles){
        $display=if($p){$p}else{'Launcher default'}
        [void]$on.Items.Add($display)
    }
    if(!$profiles.Count){throw 'This launcher has no profiles yet. Make one in the launcher, then try again.'}
    $on.SelectedIndex=[math]::Max(0,[array]::IndexOf($profiles,'Main'))
    $label.Text=[IO.Path]::GetFileName((Split-Path $path))
    if($preferred -or ($PSBoundParameters.ContainsKey("preferred") -and $path -like "*\Windower.exe")){
        $i=[array]::IndexOf($profiles,$preferred)
        if($i -lt 0){throw 'That profile is gone. Go back and pick your launcher again.'}
        $on.SelectedIndex=$i
    }elseif($path -like '*\Ashita-cli.exe'){
        $valid=@($profiles|Where-Object {$_ -notlike 'example*' -and (Resolve-Game $path $_)})
        if(!$valid.Count){throw 'Setup did not find an Ashita profile that starts the game. Make one in Ashita, then try again.'}
        $on.SelectedIndex=[array]::IndexOf($profiles,$valid[0])
        if($valid.Count -gt 1){$on.SelectedIndex=-1}
    }
    Sync-Game
}
function Run-Setup([ValidateSet("Check","Install")]$action,[switch]$Quick){
    Sync-Game
    if(!$game.Text){throw 'Setup could not find the game this profile starts. Check the profile in your launcher.'}
    $root=Split-Path $game.Text
    $main=$profiles[$on.SelectedIndex]
    if($main -match '["\r\n]'){throw 'This profile name has a character Setup cannot use. Rename it in your launcher.'}
    if([IO.Path]::GetFileName($client.Text) -match '^VanaCore.*\.(exe|bat|cmd)$'){
        $renderer=Get-VanaCoreRenderer $client.Text $main
        if($renderer -ne 'd3d8'){throw "Clarity only works with VanaCore on DirectX 8, and this profile is set to something else (renderer=$renderer). In your launcher, change the renderer to DirectX 8, then run Setup again. If you want to stay on DirectX 12, use VanaCore's own DLSS instead (type /vana in the game)."}
    }
    $params=@{Target=$root;GuidedFiles=$script:runtimeChoices.Clone()}
    if([IO.Path]::GetFileName($client.Text) -match '^VanaCore.*\.(exe|bat|cmd)$'){$vanaIni=Get-VanaCoreIni $client.Text $main;if(!$vanaIni){$vanaIni='vanacore.ini'};$params.VanaCoreIni=Join-Path (Split-Path $client.Text) $vanaIni}
    if($client.Text -like '*\Windower.exe'){
        $params.Windower=Split-Path $client.Text
        # Only the main profile gets the Windower changes. Other profiles stay as they are and start with Clarity off
        # through the OFF desktop shortcut offered after installing.
        $params.MainProfile=[string]$main
    }
    if($params.Windower){
        $current=@(Get-Choices $client.Text)
        if($on.SelectedIndex -ge $current.Count -or $current[$on.SelectedIndex] -ne $main -or
           (Resolve-Game $client.Text $main) -ne $game.Text){
            throw 'Your Windower profiles changed while Setup was open. Pick your launcher again.'
        }
    }
    $log.Visible=$false
    $details.Text="Show details"
    $log.Clear()
    $report=@(& "$PSScriptRoot\Setup.ps1" @params -Action Check)
    $errorsFound=@($report -match '^NEEDED:')
    if($action -eq 'Install' -and $errorsFound.Count -and !($errorsFound -notmatch '^NEEDED: Select verified file ')){
        $needed=@($errorsFound | ForEach-Object {$_ -replace '^NEEDED: Select verified file ',''})
        $adapters=@(Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue | ForEach-Object Name)
        $spec=Get-RuntimeSpec $adapters
        $summary.Text='Almost ready'
        $how.Text='Clarity needs NVIDIA files from you before it can install. Nothing has been changed yet.'
        $form.Refresh()
        $selected=Request-RuntimeFiles $form $spec $needed "Install Clarity in $root" $true
        if(!$selected){
            $summary.Text='Install canceled'
            $how.Text='Nothing was changed. Pick your launcher to try again.'
            return
        }
        foreach($key in $selected.Keys){$params.GuidedFiles[$key]=$selected[$key]}
        Sync-Game
        if((Split-Path $game.Text) -ne $root){throw 'This profile now starts a different game. Pick it again.'}
        $report=@(& "$PSScriptRoot\Setup.ps1" @params -Action Check)
        $summary.Text='Installing Clarity'
    }
    $log.Lines=[string[]]$report
    if($report -match '^NEEDED:|^WARNING: ReShade.ini sets' -or !($report -match '^File prerequisites passed')){$summary.Text="Clarity was not installed";$how.Text="Nothing was changed. Click Show details to see why.";return}
    if($action -eq 'Check'){return}
    if($action -eq 'Install'){
        if(!$params.Windower -and (Test-Path -LiteralPath "$root\dxgi.dll") -and (Test-Path -LiteralPath "$PSScriptRoot\payload\windower\dxgi.dll") -and (Get-FileHash -LiteralPath "$root\dxgi.dll").Hash -eq (Get-FileHash -LiteralPath "$PSScriptRoot\payload\windower\dxgi.dll").Hash){
            throw 'Clarity was installed here through Windower. To update it, click Windower instead.'
        }
        if(!$Quick -and [Windows.Forms.MessageBox]::Show("Install Clarity for $($label.Text)? Setup backs up any files it replaces.",'Clarity','YesNo') -ne 'Yes'){return}
        $log.AppendText("`r`n")
        # Keep explicit inputs stable through the installer's final hash check and copy.
        $locks=[Collections.Generic.List[IO.FileStream]]::new()
        try{
            foreach($file in $params.GuidedFiles.Values){
                $locks.Add([IO.File]::OpenRead($file))
            }
            & "$PSScriptRoot\Setup.ps1" @params -Action Install | ForEach-Object {$log.AppendText("$_`r`n")}
        }finally{foreach($stream in $locks){$stream.Dispose()}}
        if($log.Text -notmatch '(?m)^Installed\. Backup:'){throw 'The install did not finish. Click Show details to see why.'}
        $summary.Text='Clarity is installed'
        if($params.Windower){
            # Windower main: stock ReShade, started with its keyboard hooks off so Windower keeps blocking console text and binds.
            $mainLink=New-GameLink $script:desktopFolder $root $client.Text $main $false (Get-ProfileTitle $main) -WindowerMain
            $how.Text="Always start your main from the desktop with $([IO.Path]::GetFileNameWithoutExtension($mainLink)). If you start it another way, what you type in the Windower console also shows up in chat. "+(Add-OffShortcuts $root $main)
        }else{
            $how.Text=$(if($client.Text -match '\\VanaCore[^\\]*$'){(@($report -match '^VanaCore: turn' -replace '^VanaCore: t','T') -join ' ')+' '}else{'Start your main the way you always do. '})+(Add-OffShortcuts $root $main)
        }
    }
}
$client=New-Object Windows.Forms.TextBox
$game=New-Object Windows.Forms.TextBox
$null=Widget Label 'How do you start the game?' 25 64 710
function Show-Picker($show){
    foreach($control in $form.Controls){
        if($control.Top -ge 276 -and $control -ne $panel){$control.Visible=!$show}
    }
    $log.Visible=$false
    $details.Text="Show details"
    $panel.Visible=$show
}
function Choose-Launcher($kind){
    Show-Picker $false
    $form.ClientSize=New-Object Drawing.Size(760,780)
    $client.Clear()
    $game.Clear()
    $on.Items.Clear()
    $summary.Text="Looking for $kind"
    $how.Text="This can take a few seconds."
    $log.Text="Looking for $kind..."
    $form.Refresh()
    $script:catalog=@(Get-ClientCatalog)
    if($script:extraRoot){$script:catalog+=@(Get-ClientCatalog -Roots @($script:extraRoot))}
    $items=@(Find-Client $kind | Sort-Object Path,Profile -Unique)
    if(!$items.Count){throw "Setup did not find a $kind profile that starts the game. If your game is in an unusual place, click Game not found? and pick that folder. If you have no profile yet, make one in your launcher first."}
    if($items.Count -eq 1){Use-Client $items[0];return}
    $picker.Items.Clear()
    foreach($entry in $items){
        $row=New-Object Windows.Forms.ListViewItem($entry.Name)
        $row.Tag=$entry
        [void]$row.SubItems.Add((Split-Path $entry.Path))
        $same=@($script:catalog|Where-Object {(Split-Path $_.Game) -eq (Split-Path $entry.Game)})
        [void]$row.SubItems.Add($(if($same.Count -gt 1){'Shared'}else{'Its own'}))
        [void]$picker.Items.Add($row)
    }
    $heading.Text="Which $kind profile is your main?"
    Show-Picker $true
    $panel.BringToFront()
}
function Use-Client($found){
    Show-Picker $false
    Select-Client $found.Path $found.Profile
    $label.Text=$found.Label
    $summary.Text="Installing Clarity on "+$found.Name
    $form.Refresh()
    if(!$game.Text -or $game.Text -ne $found.Game){throw 'This profile changed while Setup was open. Pick your launcher again.'}
    if($TestOnly){Run-Setup Check}else{Run-Setup Install -Quick}
}
ActionButton 'Retail' 25 95 170 {Choose-Launcher Retail}
ActionButton 'Ashita' 205 95 170 {Choose-Launcher Ashita}
ActionButton 'Windower' 385 95 170 {Choose-Launcher Windower}
ActionButton 'VanaCore' 565 95 170 {Choose-Launcher VanaCore}
$null=Widget Label 'Click one, then pick your main. Setup tells you if any files are missing.' 25 144 440 46
$on=New-Object Windows.Forms.ComboBox
$label=New-Object Windows.Forms.TextBox
$summary=Widget Label 'Install' 25 212 710 42
$summary.Font=New-Object Drawing.Font('Segoe UI Semibold',15)
$how=Widget Label 'Install Clarity on the character you play most.' 25 263 710 65
$log=Widget TextBox '' 25 336 710 280
$log.Multiline=$true
$log.Height=280
$log.ReadOnly=$true
$log.ScrollBars='Vertical'
$log.Visible=$false
ActionButton 'Show details' 510 638 225 {
    $log.Visible=!$log.Visible
    $this.Text=if($log.Visible){'Hide details'}else{'Show details'}
}
$details=$form.Controls[$form.Controls.Count-1]
ActionButton 'Back to launchers' 25 638 215 {$form.ClientSize=New-Object Drawing.Size(760,275)}
ActionButton 'Options' 612 140 124 {
    $options=Get-OptionsForm
    try{[void]$options.ShowDialog($form)}finally{$options.Dispose()}
}
ActionButton 'Game not found?' 475 140 128 {
    $browse=New-Object Windows.Forms.FolderBrowserDialog
    $browse.Description='Pick the folder your game is in.'
    $browse.ShowNewFolderButton=$false
    if($browse.ShowDialog() -eq 'OK'){
        $script:extraRoot=$browse.SelectedPath
        $form.ClientSize=New-Object Drawing.Size(760,780)
        Show-Picker $false
        $summary.Text='Folder added'
        $how.Text="Now click your launcher above."
        $log.Text='Folder added. Click your launcher above.'
    }
}
$panel=Widget Panel '' 10 196 740 498
$panel.Visible=$false
$heading=Widget Label '' 12 8 710 35
$heading.Font=New-Object Drawing.Font('Segoe UI Semibold',14)
$picker=Widget ListView '' 12 50 715 320
$picker.View='Details'
$picker.FullRowSelect=$true
$picker.MultiSelect=$false
$picker.HideSelection=$false
[void]$picker.Columns.Add('Profile',270)
[void]$picker.Columns.Add('Folder',330)
[void]$picker.Columns.Add('Game files',90)
$hint=Widget Label 'Clarity will be on for the profile you pick. "Shared" means other profiles use the same game. Setup can make a Clarity OFF shortcut for those after it installs.' 12 378 710 55
foreach($c in $heading,$picker,$hint){$panel.Controls.Add($c)}
ActionButton 'Install selected' 510 440 214 {
    if(!$picker.SelectedItems.Count){throw 'Pick a profile first.'}
    Use-Client $picker.SelectedItems[0].Tag
}
$panel.Controls.Add($form.Controls[$form.Controls.Count-1])
ActionButton 'Back' 12 440 120 {Show-Picker $false;$form.ClientSize=New-Object Drawing.Size(760,275)}
$panel.Controls.Add($form.Controls[$form.Controls.Count-1])
# Move only top-level controls. Picker rows keep their panel-relative positions.
foreach($control in $form.Controls){$control.Top+=80}
$banner=Widget Panel '' 0 0 760 128
$banner.BackColor=[Drawing.Color]::FromArgb(8,19,34)
function Add-Art($name,$left,$width){
    $picture=New-Object Windows.Forms.PictureBox
    $picture.SetBounds($left,6,$width,116)
    $picture.SizeMode='Zoom'
    $picture.AccessibleName=$name
    $picture.Image=[Drawing.Image]::FromFile("$PSScriptRoot\Artwork\$name.png")
    $picture.Add_Disposed({$this.Image.Dispose()})
    if($name -ne 'Clarity'){
        $picture.Cursor='Hand'
        $picture.Add_Click({
            $viewer=New-Object Windows.Forms.Form
            $viewer.Icon=$form.Icon
            $viewer.Text='Final Fantasy XI   |   Original and Clarity'
            $viewer.StartPosition='CenterParent'
            $viewer.BackColor=$banner.BackColor
            $area=[Windows.Forms.Screen]::FromControl($form).WorkingArea
            $width=[int][Math]::Min(1280,[Math]::Min($area.Width-60,($area.Height-100)*16/9))
            $viewer.ClientSize=New-Object Drawing.Size($width,([int]($width*9/16)))
            $viewer.BackgroundImage=$this.Image
            $viewer.BackgroundImageLayout='Zoom'
            $viewer.KeyPreview=$true
            $viewer.Add_KeyDown({if($_.KeyCode -eq 'Escape'){$this.Close()}})
            try{[void]$viewer.ShowDialog($form)}finally{$viewer.BackgroundImage=$null;$viewer.Dispose()}
        })
    }
    $banner.Controls.Add($picture)
}
Add-Art Clarity 8 222
Add-Art Elvaan 239 165
Add-Art Tarutaru 412 165
Add-Art Hume 585 165
$form.ClientSize=New-Object Drawing.Size(760,275)
if((Split-Path $PSScriptRoot -Leaf) -like '*-TEST-ONLY'){$form.Text+=' | LOCAL TEST'}
$form.Add_Shown({$this.Activate()})
if(!$TestOnly){[void]$form.ShowDialog()}









