param([switch]$TestOnly)
$ErrorActionPreference='Stop'
. "$PSScriptRoot\Detection.ps1"
. "$PSScriptRoot\Options.ps1"
. "$PSScriptRoot\Runtime.ps1"
Add-Type -AssemblyName System.Windows.Forms,System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()
# Get-Choices (the saved profiles of a launcher) is in Detection.ps1.
function New-GameLink($folder,$root,$file,$profile,$disabled,$label,[switch]$NoReplace){
    $name=[IO.Path]::GetFileNameWithoutExtension($file)
    if($name -eq 'VanaCore' -and $profile){throw 'VanaCore profiles start from your launcher (for example the CatsEyeXI launcher), which logs in for them. Setup cannot make a shortcut for one.'}
    $mode=if($disabled){'OFF'}else{'ON'}
    $link=Join-Path $folder (("Clarity $label - $name - $mode" -replace '[\\/:*?"<>|]','_')+'.lnk')
    
    if($NoReplace){$link=Join-Path $folder (("Clarity $label - $mode" -replace '[\\/:*?"<>|]','_')+'.lnk')}
    $obj=(New-Object -ComObject WScript.Shell).CreateShortcut($link)
    if(Test-Path -LiteralPath $link){
        if($NoReplace){throw "A shortcut already has this name. Choose another name."}
        if($obj.Description -notlike "Clarity $mode *" -or $obj.WorkingDirectory -ne (Split-Path $file)){throw "Existing shortcut belongs to another setup. Choose a different set name. $link"}
        $obj.Arguments=''
    }
    $obj.WorkingDirectory=Split-Path $file
    $obj.IconLocation="$file,0"
    if($disabled){
        $obj.TargetPath="$root\FFXI-Clarity-multibox\ClarityOff.exe"
        $obj.Arguments='--off "'+$file+'" "'+$profile+'"'
    }else{
        $obj.TargetPath=$file
        if($profile){$obj.Arguments=$(if($name -eq 'Windower'){'-p='}else{''})+'"'+$profile+'"'}
    }
    $obj.Description="Clarity $mode  $profile"
    $obj.Save()
    $link
}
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
function Add-OffShortcuts($root,$main){
    if($client.Text -like '*\VanaCore.exe'){return 'Start the game from your launcher as usual.'}
    $others=@(Get-OtherProfiles $main)
    if(!$others.Count){return 'Playing more accounts on this same profile? Options > Shortcuts makes a Clarity OFF shortcut for them.'}
    if(![IO.File]::Exists("$root\FFXI-Clarity-multibox\ClarityOff.exe")){return 'Options > Shortcuts makes Clarity OFF shortcuts for your other accounts.'}
    if(Test-OffBlocked $root){return 'Your ReShade.ini sets [INSTALL] BasePath, so OFF shortcuts cannot switch Clarity off. Remove that line, then use Options > Shortcuts.'}
    $todo=@($others|Where-Object {![IO.File]::Exists((Join-Path $script:desktopFolder ((('Clarity '+(Get-ProfileTitle $_)+' - OFF') -replace '[\\/:*?"<>|]','_')+'.lnk')))})
    $names=@($others|ForEach-Object {'Clarity '+(Get-ProfileTitle $_)+' - OFF'})
    if(!$todo.Count){return "Start your other accounts with $($names -join ', ') on your desktop."}
    $list=@($todo|ForEach-Object {Get-ProfileTitle $_}) -join ', '
    if((Confirm-Setup "Do you play more than one account?`r`n`r`nSetup can add a desktop shortcut that starts $list with Clarity off. Use it for every extra account and start your main as usual.`r`n`r`nAdd the shortcut?") -ne 'Yes'){return 'No shortcut added. Options > Shortcuts can add one later.'}
    foreach($p in $todo){$null=New-GameLink $script:desktopFolder $root $client.Text $p $true (Get-ProfileTitle $p) -NoReplace}
    "Start every extra account with $($names -join ', ') on your desktop."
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
        try { & $this.Tag } catch {$summary.Text="Setup stopped";$how.Text=$_.Exception.Message;$log.AppendText("`r`n"+$_.Exception.Message+"`r`n");[void][Windows.Forms.MessageBox]::Show($_.Exception.Message,'Clarity')}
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
    if(!$profiles.Count){throw 'Create a profile in your launcher first.'}
    $on.SelectedIndex=[math]::Max(0,[array]::IndexOf($profiles,'Main'))
    $label.Text=[IO.Path]::GetFileName((Split-Path $path))
    if($preferred -or ($PSBoundParameters.ContainsKey("preferred") -and $path -like "*\Windower.exe")){
        $i=[array]::IndexOf($profiles,$preferred)
        if($i -lt 0){throw 'The saved shortcut refers to a missing profile.'}
        $on.SelectedIndex=$i
    }elseif($path -like '*\Ashita-cli.exe'){
        $valid=@($profiles|Where-Object {$_ -notlike 'example*' -and (Resolve-Game $path $_)})
        if(!$valid.Count){throw 'Save a working Ashita profile before opening Setup.'}
        $on.SelectedIndex=[array]::IndexOf($profiles,$valid[0])
        if($valid.Count -gt 1){$on.SelectedIndex=-1}
    }
    Sync-Game
}
function Run-Setup([ValidateSet("Check","Install")]$action,[switch]$Quick){
    Sync-Game
    if(!$game.Text){throw 'No matching game found. Check your saved launcher profile.'}
    $root=Split-Path $game.Text
    $main=$profiles[$on.SelectedIndex]
    if($main -match '["\r\n]'){throw 'Invalid profile name.'}
    if([IO.Path]::GetFileName($client.Text) -match '^VanaCore.*\.(exe|bat|cmd)$'){
        $renderer=Get-VanaCoreRenderer $client.Text $main
        if($renderer -ne 'd3d8'){throw "VanaCore draws this profile with its own renderer (renderer=$renderer), so the game never loads Clarity's files and installing would change nothing. Use VanaCore's built-in DLSS (/vana, DLSS panel), or choose the DirectX 8 renderer (renderer=d3d8) for this profile in your launcher and run Setup again."}
    }
    $params=@{Target=$root}
    if(!(Test-Path -LiteralPath "$root\host64\nvngx_dlssnr.dll") -or !(Test-Path -LiteralPath "$root\host64\nvngx_dlss.dll")){
        foreach($other in $script:catalog){
            try{
                $loader=$other.Game
                $candidate=Join-Path (Split-Path $loader) 'host64'
                if((Test-Path -LiteralPath "$candidate\nvngx_dlssnr.dll") -and (Get-FileHash -LiteralPath "$candidate\nvngx_dlssnr.dll").Hash -eq '8270B350CD82DE5CE89806872CDD6B6A9249B80836B91BBEB3573470744CC206' -and (Test-Path -LiteralPath "$candidate\nvngx_dlss.dll") -and (Get-FileHash -LiteralPath "$candidate\nvngx_dlss.dll").Hash -eq '3975567B8943C53ACCE397F2B72380092F84F162D00B0D2C7D08A1025C563983'){
                    $params.LocalRuntimeFolder=$candidate
                    break
                }
            }catch{continue}
        }
    }
    if($client.Text -like '*\Windower.exe'){
        $params.Windower=Split-Path $client.Text
        # Only the main profile gets the Windower changes. Other profiles stay as they are and start with Clarity off
        # through the OFF desktop shortcut offered after installing.
        $params.MainProfile=[string]$main
    }
    if($params.Windower){
        $doc=New-Object Xml.XmlDocument
        $doc.XmlResolver=$null
        $doc.Load("$($params.Windower)\settings.xml")
        $node=$doc.SelectNodes('/settings/profile')[$on.SelectedIndex]
        if($node.GetAttribute('name') -ne $main){throw 'Profiles changed. Select the launcher again.'}
        $exe=$node.SelectSingleNode('executable')
        $value=if($exe -and $exe.InnerText.Trim()){$exe.InnerText.Trim()}else{'pol.exe'}
        if(![IO.Path]::IsPathRooted($value)){$value=Join-Path $root $value}
        if([IO.Path]::GetFullPath($value) -ne $game.Text){throw 'Choose a profile that uses the selected game executable.'}
    }
    $log.Visible=$false
    $details.Text="Show details"
    $log.Clear()
    $report=@(& "$PSScriptRoot\Setup.ps1" @params -Action Check)
    $errorsFound=@($report -match '^NEEDED:')
    if($action -eq 'Install' -and $errorsFound.Count -and !($errorsFound -notmatch '^NEEDED: Supply Dependencies\\nvngx_dlss(nr)?\.dll ')){
        $how.Text='Finding required files and downloading any missing components...'
        $form.Refresh()
        $gpuNames=@(Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue|ForEach-Object Name)
        $newCard=[bool]($gpuNames -match 'GeForce RTX 50\d0|Blackwell')
        if(!$newCard -and !($gpuNames -match 'GeForce RTX [234]0\d0')){throw 'Could not identify a supported RTX generation for automatic download.'}
        $cache=Join-Path $env:LOCALAPPDATA ('Clarity\Runtime\'+$(if($newCard){'RTX50'}else{'RTX20-40'}))
        $folders=@("$HOME\Downloads","$PSScriptRoot\Dependencies")
        foreach($entry in $script:catalog){
            $base=Split-Path $entry.Game
            $folders+=@("$base\host64","$base\dlss",$base)
        }
        foreach($message in $errorsFound){
            if($message -match 'Dependencies\\(nvngx_dlss(nr)?\.dll) '){Get-ClarityRuntime $Matches[1] $cache ($folders|Select-Object -Unique) $newCard}
        }
        $params.LocalRuntimeFolder=$cache
        $report=@(& "$PSScriptRoot\Setup.ps1" @params -Action Check)
        $how.Text='Your desktop will stay unchanged.'
    }
    $log.Lines=[string[]]$report
    if($report -match '^NEEDED:|^WARNING: ReShade.ini sets' -or !($report -match '^File prerequisites passed')){$summary.Text="Installation stopped";$how.Text="No changes were made. Open Details to see why.";return}
    if($action -eq 'Check'){return}
    if($action -eq 'Install'){
        if(!$params.Windower -and (Test-Path -LiteralPath "$root\dxgi.dll") -and (Test-Path -LiteralPath "$PSScriptRoot\payload\windower\dxgi.dll") -and (Get-FileHash -LiteralPath "$root\dxgi.dll").Hash -eq (Get-FileHash -LiteralPath "$PSScriptRoot\payload\windower\dxgi.dll").Hash){
            throw 'This game already uses the Windower build. Update through Windower, then use Options > Shortcuts to preserve the keyboard fix.'
        }
        if(!$Quick -and [Windows.Forms.MessageBox]::Show("Install Clarity for $($label.Text)? Existing game files will be backed up.",'Clarity','YesNo') -ne 'Yes'){return}
        $log.AppendText("`r`n")
        & "$PSScriptRoot\Setup.ps1" @params -Action Install | ForEach-Object {$log.AppendText("$_`r`n")}
        if($log.Text -notmatch '(?m)^Installed\. Backup:'){throw 'Setup did not finish.'}
        $summary.Text='Clarity installed'
        $how.Text='Start your main with your usual launcher. '+(Add-OffShortcuts $root $main)
    }
}
$client=New-Object Windows.Forms.TextBox
$game=New-Object Windows.Forms.TextBox
$null=Widget Label 'Which launcher do you use?' 25 64 710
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
    $summary.Text="Finding $kind installations"
    $how.Text="Setup asks before adding any desktop shortcut."
    $log.Text="Looking for $kind..."
    $form.Refresh()
    $script:catalog=@(Get-ClientCatalog)
    if($script:extraRoot){$script:catalog+=@(Get-ClientCatalog -Roots @($script:extraRoot))}
    $items=@(Find-Client $kind | Sort-Object Path,Profile -Unique)
    if(!$items.Count){throw "No working $kind profile found. Use Scan folder to search your games library, or save a profile in your launcher first."}
    if($items.Count -eq 1){Use-Client $items[0];return}
    $picker.Items.Clear()
    foreach($entry in $items){
        $row=New-Object Windows.Forms.ListViewItem($entry.Name)
        $row.Tag=$entry
        [void]$row.SubItems.Add((Split-Path $entry.Path))
        $same=@($script:catalog|Where-Object {(Split-Path $_.Game) -eq (Split-Path $entry.Game)})
        [void]$row.SubItems.Add($(if($same.Count -gt 1){'Shared'}else{'Separate'}))
        [void]$picker.Items.Add($row)
    }
    $heading.Text="Which $kind server or profile do you use?"
    Show-Picker $true
    $panel.BringToFront()
}
function Use-Client($found){
    Show-Picker $false
    Select-Client $found.Path $found.Profile
    $label.Text=$found.Label
    $summary.Text="Installing Clarity for "+$found.Kind+" / "+$found.Name
    $form.Refresh()
    if(!$game.Text -or $game.Text -ne $found.Game){throw 'The profile changed. Scan again before installing.'}
    if($TestOnly){Run-Setup Check}else{Run-Setup Install -Quick}
}
ActionButton 'Retail' 25 95 170 {Choose-Launcher Retail}
ActionButton 'Ashita' 205 95 170 {Choose-Launcher Ashita}
ActionButton 'Windower' 385 95 170 {Choose-Launcher Windower}
ActionButton 'VanaCore' 565 95 170 {Choose-Launcher VanaCore}
$null=Widget Label 'Click to install. Choose a profile if several are found.' 25 144 440 46
$on=New-Object Windows.Forms.ComboBox
$label=New-Object Windows.Forms.TextBox
$summary=Widget Label 'Installation details' 25 212 710 42
$summary.Font=New-Object Drawing.Font('Segoe UI Semibold',15)
$how=Widget Label 'Install on your main profile. Setup asks before adding any desktop shortcut.' 25 263 710 65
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
ActionButton 'Scan folder' 475 140 128 {
    $browse=New-Object Windows.Forms.FolderBrowserDialog
    $browse.Description='Choose a games library to scan for additional installations.'
    $browse.ShowNewFolderButton=$false
    if($browse.ShowDialog() -eq 'OK'){
        $script:extraRoot=$browse.SelectedPath
        $form.ClientSize=New-Object Drawing.Size(760,780)
        Show-Picker $false
        $summary.Text='Library added'
        $how.Text="Choose your launcher above."
        $log.Text='Library added for this session. Click your launcher above.'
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
[void]$picker.Columns.Add('Server / profile',270)
[void]$picker.Columns.Add('Installation',330)
[void]$picker.Columns.Add('Game files',90)
$hint=Widget Label 'Select the profile of your main character. Clarity runs on it. Shared profiles start the same game; after installing, Setup offers a Clarity OFF shortcut for them.' 12 378 710 55
foreach($c in $heading,$picker,$hint){$panel.Controls.Add($c)}
ActionButton 'Install selected' 510 440 214 {
    if(!$picker.SelectedItems.Count){throw 'Select a server or profile first.'}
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
if(!$TestOnly){[void]$form.ShowDialog()}









