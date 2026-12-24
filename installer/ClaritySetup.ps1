# The clickable window for Check / Install / Test / Restore. It only finds the game folder and then runs Setup.ps1
# with the same parameters you could type yourself; every line Setup.ps1 prints is shown in the box.
# Started by "Clarity Setup.cmd". No program is installed, no shortcut is created, nothing is downloaded.
param([switch]$TestOnly)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Windows.Forms,System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()
# Anything that goes wrong while the window is built is shown, not lost with the minimised console.
trap{[void][Windows.Forms.MessageBox]::Show("Clarity Setup could not start.`r`n`r`n$($_.Exception.Message)",'Clarity');exit 1}
$setup=Join-Path $PSScriptRoot 'Setup.ps1'
$script:kind=$null;$script:target=$null;$script:extra=@();$script:winDir=$null

# ---------- finding the game folder (reads only) ----------
function Read-Ini([string]$path,[string]$section,[string]$key){
    if(![IO.File]::Exists($path)){return}
    $in=$false
    foreach($line in [IO.File]::ReadAllLines($path)){
        if($line -match '^\s*\[([^\]]+)\]'){$in=$Matches[1].Trim() -eq $section;continue}
        if($in -and $line -match ('^\s*'+[regex]::Escape($key)+'\s*=\s*(.*)$')){return $Matches[1].Trim().Trim('"')}
    }
}
function Get-RetailFolder {
    foreach($k in 'PlayOnlineUS','PlayOnlineEU','PlayOnline'){
        $pol=(Get-ItemProperty -Path "HKLM:\SOFTWARE\WOW6432Node\$k\InstallFolder" -ErrorAction SilentlyContinue).'1000'
        if($pol -and (Test-Path -LiteralPath (Join-Path $pol 'pol.exe'))){return [IO.Path]::GetFullPath($pol).TrimEnd('\')}
    }
}
# The nearest folder at or above this package that holds $file (the package normally sits inside the game folder).
function Find-Above([string]$file){
    $d=$PSScriptRoot
    for($i=0;$i -lt 5 -and $d;$i++){if(Test-Path -LiteralPath (Join-Path $d $file)){return $d};$d=Split-Path $d -Parent}
}
function Ask-Folder([string]$what,[string]$file){
    $b=New-Object Windows.Forms.FolderBrowserDialog
    $b.Description="Choose the folder that holds $what."
    $b.ShowNewFolderButton=$false
    while($b.ShowDialog($form) -eq 'OK'){
        if(!$file -or (Test-Path -LiteralPath (Join-Path $b.SelectedPath $file))){return $b.SelectedPath}
        [void][Windows.Forms.MessageBox]::Show("There is no $file in that folder.",'Clarity')
    }
}
# Ashita: each boot profile (config\boot\*.ini) names the loader the game runs in; none named means retail pol.exe.
function Get-AshitaProfiles([string]$dir){
    foreach($f in @(Get-ChildItem -LiteralPath (Join-Path $dir 'config\boot') -Filter '*.ini' -File -ErrorAction SilentlyContinue | Sort-Object Name)){
        if($f.Name -like 'example*'){continue}
        $file=Read-Ini $f.FullName 'ashita.boot' 'file'
        $folder=$null
        if($file){
            if(![IO.Path]::IsPathRooted($file)){$file=Join-Path $dir $file}
            $file=[IO.Path]::GetFullPath($file);if(Test-Path -LiteralPath $file){$folder=Split-Path $file}
        }else{$folder=Get-RetailFolder}
        if($folder){[pscustomobject]@{Name=$f.BaseName;Folder=$folder.TrimEnd('\')}}
    }
}
# Windower: a profile's <executable> is the loader the game runs in; pol.exe (retail) when unset.
function Get-WindowerProfiles([string]$dir){
    $text=[IO.File]::ReadAllText((Join-Path $dir 'settings.xml')).TrimStart([char]0xFEFF) -replace '^<\?xml[^>]*\?>',''
    $doc=New-Object Xml.XmlDocument;$doc.LoadXml($text)
    foreach($node in $doc.SelectNodes('/settings/profile')){
        $exe=$node.SelectSingleNode('executable');$exe=$(if($exe -and $exe.InnerText.Trim()){$exe.InnerText.Trim()}else{'pol.exe'})
        $full=$null
        if([IO.Path]::IsPathRooted($exe)){$full=$exe}
        elseif(Test-Path -LiteralPath (Join-Path $dir $exe)){$full=Join-Path $dir $exe}
        else{$r=Get-RetailFolder;if($r -and (Test-Path -LiteralPath (Join-Path $r $exe))){$full=Join-Path $r $exe}}
        if($full -and (Test-Path -LiteralPath $full)){[pscustomobject]@{Name=$node.GetAttribute('name');Folder=(Split-Path ([IO.Path]::GetFullPath($full))).TrimEnd('\')}}
    }
}
function Show-Name([string]$n){if($n){$n}else{'(default profile)'}}

# ---------- window ----------
$form=New-Object Windows.Forms.Form
$form.Text='Clarity  |  Final Fantasy XI'
$form.Font=New-Object Drawing.Font('Segoe UI',10)
$form.StartPosition='CenterScreen';$form.FormBorderStyle='FixedSingle';$form.MaximizeBox=$false
$form.BackColor=[Drawing.Color]::White
$ico=Join-Path $PSScriptRoot 'Artwork\Clarity.ico'
if(Test-Path -LiteralPath $ico){try{$form.Icon=[Drawing.Icon]::new($ico)}catch{}}
$small=New-Object Drawing.Size(760,292);$large=New-Object Drawing.Size(760,760)
$form.ClientSize=$small
function Widget($type,$text,$x,$y,$w,$h=30,$parent=$form){
    $c=New-Object "Windows.Forms.$type";$c.SetBounds($x,$y,$w,$h);$c.Text=$text;$parent.Controls.Add($c);$c
}
function ActionButton($text,$x,$y,$w,[scriptblock]$action,$parent=$form){
    $b=Widget Button $text $x $y $w 36 $parent
    $b.FlatStyle='Flat';$b.BackColor=[Drawing.Color]::FromArgb(21,65,91);$b.ForeColor=[Drawing.Color]::White;$b.Tag=$action
    $b.Add_Click({
        try{& $this.Tag}catch{Set-Status 'Stopped' $_.Exception.Message;[void][Windows.Forms.MessageBox]::Show($_.Exception.Message,'Clarity')}
        finally{$form.UseWaitCursor=$false}
    })
    $b
}
$banner=Widget Panel '' 0 0 760 128
$banner.BackColor=[Drawing.Color]::FromArgb(8,19,34)
$left=8
foreach($art in @(@('Clarity',222),@('Elvaan',165),@('Tarutaru',165),@('Hume',165))){
    $file=Join-Path $PSScriptRoot "Artwork\$($art[0]).png"
    if(Test-Path -LiteralPath $file){
        try{
            $pic=New-Object Windows.Forms.PictureBox;$pic.SetBounds($left,6,$art[1],116);$pic.SizeMode='Zoom'
            $pic.Image=[Drawing.Image]::FromFile($file);$pic.Add_Disposed({if($this.Image){$this.Image.Dispose()}});$banner.Controls.Add($pic)
        }catch{}
    }
    $left+=$art[1]+8
}
if(!$banner.Controls.Count){$t=Widget Label 'FINAL FANTASY XI   DLSS 5 Clarity' 20 44 700 40 $banner;$t.ForeColor=[Drawing.Color]::White;$t.Font=New-Object Drawing.Font('Segoe UI Semibold',18)}
$null=Widget Label 'How do you start the game?' 25 142 710
$null=ActionButton 'Retail' 25 172 170 {Choose 'Retail'}
$null=ActionButton 'Ashita' 205 172 170 {Choose 'Ashita'}
$null=ActionButton 'Windower' 385 172 170 {Choose 'Windower'}
$null=ActionButton 'VanaCore' 565 172 170 {Choose 'VanaCore'}
$null=Widget Label 'Click one. Nothing is changed until you press Install.' 25 226 440 50
$null=ActionButton 'Game not found?' 475 222 126 {
    $picked=Ask-Folder 'the program your game runs in (pol.exe, xiloader.exe or VanaCore.exe)' $null
    if($picked){$script:kind='Folder';$script:winDir=$null;$off.Items.Clear();Fill-Choice '' @() $null;Use-Target $picked @()}
}
$null=ActionButton 'Read me' 612 222 124 {Start-Process -FilePath notepad.exe -ArgumentList "`"$(Join-Path $PSScriptRoot 'README.md')`""}

$status=Widget Label '' 25 300 710 34;$status.Font=New-Object Drawing.Font('Segoe UI Semibold',14)
$detail=Widget Label '' 25 336 710 44
$null=Widget Label 'Game folder' 25 386 100 24
$folderBox=Widget TextBox '' 125 383 610 26;$folderBox.ReadOnly=$true
$choiceLabel=Widget Label '' 25 420 330 24
$choice=Widget ComboBox '' 25 446 330 28;$choice.DropDownStyle='DropDownList'
$offLabel=Widget Label 'Tick the accounts that run WITHOUT Clarity (alts)' 375 420 360 24
$off=Widget CheckedListBox '' 375 446 360 76;$off.CheckOnClick=$true
$log=Widget TextBox '' 25 532 710 170;$log.Multiline=$true;$log.ReadOnly=$true;$log.ScrollBars='Vertical';$log.Font=New-Object Drawing.Font('Consolas',9)
$log.BackColor=[Drawing.Color]::FromArgb(246,248,250)
$bCheck=ActionButton 'Check' 25 712 110 {Run-Setup 'Check'}
$bInstall=ActionButton 'Install' 143 712 110 {Run-Setup 'Install'}
$bTest=ActionButton 'Test graphics card' 261 712 160 {Run-GpuTest}
$bRestore=ActionButton 'Undo (Restore)' 429 712 140 {Run-Restore}
$bOpen=ActionButton 'Open game folder' 577 712 158 {if($script:target){Start-Process -FilePath explorer.exe -ArgumentList "`"$script:target`""}}
function Set-Status($head,$text){$status.Text=$head;$detail.Text=$text;$form.Refresh()}
function Show-Lines($lines){$log.Lines=[string[]]@($lines | ForEach-Object {"$_"});$log.SelectionStart=$log.TextLength;$log.ScrollToCaret()}

# ---------- choosing ----------
function Fill-Choice($label,$items,$selected){
    $script:busy=$true
    try{
        $choice.Items.Clear();$choiceLabel.Text=$label
        foreach($i in $items){[void]$choice.Items.Add($i)}
        $choice.Visible=$choiceLabel.Visible=[bool]@($items).Count
        if(@($items).Count){$choice.SelectedIndex=[Math]::Max(0,[array]::IndexOf(@($items),$selected))}
    }finally{$script:busy=$false}
}
function Choose($k){
    $script:kind=$k;$script:winDir=$null;$script:profiles=@();$off.Items.Clear()
    switch($k){
        'Retail'{
            $f=Get-RetailFolder
            if(!$f){$f=Ask-Folder 'pol.exe (the PlayOnlineViewer folder)' 'pol.exe'}
            if($f){Fill-Choice '' @() $null;Use-Target $f @()}
        }
        'Ashita'{
            $d=Find-Above 'Ashita-cli.exe';if(!$d){$d=Ask-Folder 'Ashita-cli.exe' 'Ashita-cli.exe'};if(!$d){return}
            $script:profiles=@(Get-AshitaProfiles $d)
            if(!$script:profiles.Count){throw "No working Ashita profile found in $d\config\boot. Start the game once from Ashita, then try again, or use Game not found?"}
            Fill-Choice 'Ashita profile you play on' @($script:profiles | ForEach-Object Name) $null
            Use-Target $script:profiles[$choice.SelectedIndex].Folder @()
        }
        'Windower'{
            $d=Find-Above 'Windower.exe';if(!$d){$d=Ask-Folder 'Windower.exe' 'Windower.exe'};if(!$d){return}
            if(!(Test-Path -LiteralPath (Join-Path $d 'settings.xml'))){throw "No settings.xml in $d. Start the Windower launcher once, close it, then try again."}
            $script:winDir=$d;$script:profiles=@(Get-WindowerProfiles $d)
            if(!$script:profiles.Count){throw "No Windower profile with a game that can be found. Open the Windower launcher, check the profile, then try again."}
            Fill-Choice 'Main account (Clarity on)' @($script:profiles | ForEach-Object {Show-Name $_.Name}) $null
            Sync-Windower
        }
        'VanaCore'{
            $d=Find-Above 'VanaCore.exe';if(!$d){$d=Ask-Folder 'VanaCore.exe' 'VanaCore.exe'};if(!$d){return}
            $inis=@(Get-ChildItem -LiteralPath $d -File -Filter 'vanacore.*.ini' | Where-Object {$_.Name -ne 'vanacore.example.ini' -and (Read-Ini $_.FullName 'graphics' 'renderer') -in $null,'','d3d8'} | ForEach-Object Name)
            if($inis.Count -gt 1){Fill-Choice 'VanaCore profile (DirectX 8)' $inis $null}else{Fill-Choice '' @() $null}
            Use-Target $d @()
        }
    }
}
# Windower: the main's game folder is the target; other profiles that start the same game can be ticked as "off".
function Sync-Windower {
    $main=$script:profiles[$choice.SelectedIndex]
    $off.Items.Clear()
    foreach($p in $script:profiles){if($p -ne $main -and $p.Folder -eq $main.Folder -and $p.Name){[void]$off.Items.Add($p.Name)}}
    Use-Target $main.Folder @()
}
$choice.Add_SelectedIndexChanged({
    if($script:busy -or $choice.SelectedIndex -lt 0){return}
    try{
        if($script:kind -eq 'Windower'){Sync-Windower}
        elseif($script:kind -eq 'Ashita'){Use-Target $script:profiles[$choice.SelectedIndex].Folder @()}
        elseif($script:target){Set-Status "$($script:kind): ready to check" 'Another profile was chosen. Press Check to see what Install would do with it.';Show-Lines @()}
    }catch{Set-Status 'Stopped' $_.Exception.Message}
})
# Grown from the small start size, the window is moved up so its buttons stay on the screen; on a screen that is
# too short for it, it gets the height that fits and a scroll bar.
function Fit-Screen($wa=[Windows.Forms.Screen]::FromControl($form).WorkingArea){
    if($form.Height -gt $wa.Height){$form.AutoScroll=$true;$form.ClientSize=[Drawing.Size]::new($large.Width+[Windows.Forms.SystemInformation]::VerticalScrollBarWidth,$large.Height);$form.Height=$wa.Height}
    $form.Top=[Math]::Max($wa.Top,[Math]::Min($form.Top,$wa.Bottom-$form.Height))
}
function Use-Target($folder,$extra){
    $script:busy=$true
    try{
        $script:target=$folder;$script:extra=@($extra);$folderBox.Text=$folder
        $offLabel.Visible=$off.Visible=($script:kind -eq 'Windower' -and $off.Items.Count -gt 0)
        $form.ClientSize=$large;Fit-Screen
    }finally{$script:busy=$false}
    Set-Status "$($script:kind): ready to check" 'Press Check to see what Install would do. Nothing has been changed.'
    Show-Lines @()
    if(!$TestOnly){Run-Setup 'Check'}
}
# The parameters for Setup.ps1, exactly as they could be typed after Check.cmd / Install.cmd.
function Get-SetupArgs {
    $a=@('-Target',$script:target)
    if($script:kind -eq 'Windower'){
        $a+=@('-Windower',$script:winDir)
        $names=@($off.CheckedItems | ForEach-Object {"$_"})
        if($names.Count){$a+=@('-OffProfile',($names -join ','))}
    }
    if($script:kind -eq 'VanaCore' -and $choice.Visible -and $choice.SelectedIndex -ge 0){$a+=@('-VanaCoreIni',[string]$choice.SelectedItem)}
    $a+$script:extra
}
function Invoke-Setup($action,$more){
    $a=@('-NoProfile','-ExecutionPolicy','Bypass','-File',$setup,'-Action',$action)+@($more)
    $form.UseWaitCursor=$true;$form.Refresh()
    # Windows PowerShell builds its own module path; one inherited from PowerShell 7 breaks Get-FileHash there.
    $old=$env:PSModulePath;$env:PSModulePath=$null
    # Setup.ps1 reports a failure on the error stream; with Stop that would end this function before the text is read.
    $ErrorActionPreference='Continue'
    try{$out=@(& "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" @a 2>&1 | ForEach-Object {"$_"});$code=$LASTEXITCODE}
    finally{$env:PSModulePath=$old;$form.UseWaitCursor=$false}
    # A failure arrives as PowerShell's error record; keep its message, drop the position lines under it.
    $out=@($out | Where-Object {$_ -notmatch '^\s*(At .*:\d+ char:\d+|\+ |\+$|char:\d+$)' -and $_.Trim()})
    [pscustomobject]@{Lines=$out;Failed=($code -ne 0)}
}
function Run-Setup($action){
    if(!$script:target){throw 'Choose how you start the game first.'}
    if($action -eq 'Install'){
        if([Windows.Forms.MessageBox]::Show("Install Clarity into`r`n$($script:target)?`r`n`r`nEvery file it replaces is backed up first, and Undo (Restore) puts it all back.",'Clarity','YesNo','Question') -ne 'Yes'){return}
        Set-Status 'Installing...' 'This takes a few seconds.'
    }else{Set-Status 'Checking...' ''}
    $r=Invoke-Setup $action (Get-SetupArgs)
    Show-Lines $r.Lines
    $needed=@($r.Lines -match '^NEEDED:')
    if($action -eq 'Check'){
        if($needed.Count){Set-Status "$($needed.Count) thing$(if($needed.Count -gt 1){'s'}) to fix first" 'Nothing was changed. The NEEDED lines below say what is missing.'}
        elseif($r.Failed -or !($r.Lines -match '^File prerequisites passed')){Set-Status 'Check stopped' 'Nothing was changed. The reason is in the box below.'}
        else{Set-Status 'Ready to install' 'Check passed. Press Install; your current files are backed up first.'}
        return
    }
    $done=@($r.Lines -match '^Installed\. Backup: ')
    if($done.Count){
        Set-Status 'Clarity installed' $(if($script:kind -eq 'Windower'){'Start your accounts with the Start ... .cmd files in the FFXI-Clarity-multibox folder of the game folder. Press Test graphics card before you play.'}else{'Press Test graphics card, then start the game as usual.'})
    }else{Set-Status 'Not installed' 'Nothing was changed. The reason is in the box below.'}
}
function Run-GpuTest {
    if(!$script:target){throw 'Choose how you start the game first.'}
    $exe=Join-Path $script:target 'host64\dlss5-feed-host64.exe'
    if(!(Test-Path -LiteralPath $exe)){throw 'Install first: the helper is not in this game folder yet.'}
    Set-Status 'Testing the graphics card...' 'A helper window opens for a few seconds.'
    $form.UseWaitCursor=$true;$form.Refresh()
    $since=Get-Date
    $p=Start-Process -FilePath $exe -ArgumentList '--test' -WorkingDirectory (Split-Path $exe) -PassThru
    if(!$p.WaitForExit(180000)){try{$p.Kill()}catch{};throw 'The test did not finish in three minutes and was stopped.'}
    $logFile=Join-Path $script:target 'host64\dlss5-feed-host.log'
    $lines=@()
    if((Test-Path -LiteralPath $logFile) -and (Get-Item -LiteralPath $logFile).LastWriteTime -ge $since.AddSeconds(-2)){$lines=@(Get-Content -LiteralPath $logFile | Where-Object {$_ -match '--test finished|--test: neural|ERROR|WARNING'})}
    Show-Lines $lines
    $pass=@($lines -match '--test finished: (\d+)/\1 evaluates succeeded').Count -gt 0
    $neural=@($lines -match '--test: neural.*neural model created').Count -gt 0
    if($pass -and $neural){Set-Status 'Graphics card test passed' 'All frames evaluated and the DLSS 5 neural model was created. You can start the game.'}
    elseif($pass){Set-Status 'DLSS works, the neural model did not start' 'See README.md, Troubleshooting: usually the wrong nvngx_dlssnr.dll for this card.'}
    else{Set-Status 'Graphics card test failed' 'This points at the graphics card, its driver or the two NVIDIA files. See README.md, Troubleshooting.'}
}
# Backups of this game folder that have not been put back yet (Restore marks a finished one), newest first.
function Get-OpenBackups {
    @(Get-ChildItem -LiteralPath $script:target -Directory -Filter 'FFXI-Clarity-backup-*' -ErrorAction SilentlyContinue |
        Where-Object {(Test-Path -LiteralPath (Join-Path $_.FullName 'receipt.json')) -and !(Test-Path -LiteralPath (Join-Path $_.FullName 'restored.txt'))} | Sort-Object CreationTime -Descending)
}
function Run-Restore([switch]$NoQuestion) {
    if(!$script:target){throw 'Choose how you start the game first.'}
    $backups=Get-OpenBackups
    if(!$backups.Count){throw 'There is no Clarity backup left to undo in this game folder.'}
    $what=$(if($backups.Count -gt 1){"Install was run $($backups.Count) times here. Undo all of them, newest first?"}else{"Undo the installation from $($backups[0].CreationTime.ToString('g'))?"})
    if(!$NoQuestion -and [Windows.Forms.MessageBox]::Show("$what`r`n`r`nYour files from before are put back. Close the game first.`r`n`r`n$(($backups | ForEach-Object FullName) -join "`r`n")",'Clarity','YesNo','Question','Button2') -ne 'Yes'){return}
    Set-Status 'Restoring...' ''
    $all=@();$ok=$true
    foreach($b in $backups){
        $r=Invoke-Setup 'Restore' @('-Target',$script:target,'-Backup',$b.FullName)
        $all+=@($r.Lines | Where-Object {$_ -notmatch '^NOTE: Install was run more than once'})
        if(!(Test-Path -LiteralPath (Join-Path $b.FullName 'restored.txt'))){$ok=$false;break}
    }
    Show-Lines $all
    if($ok){Set-Status 'Clarity removed' 'Your files from before the installation are back.'}
    elseif($all -match 'stopped without writes|Backup belongs to another folder|Backup hash mismatch|Close FFXI'){Set-Status 'Restore stopped' 'This step changed nothing. The reason is in the box below; fix it and press Undo again.'}
    else{Set-Status 'Restore did not finish' 'Some files may already be back. The reason is in the box below; fix it and press Undo again.'}
}
if((Split-Path $PSScriptRoot -Leaf) -like '*-TEST-ONLY'){$form.Text+=' | LOCAL TEST'}
if(!$TestOnly){$form.Add_Shown({$form.WindowState='Normal';$wa=[Windows.Forms.Screen]::PrimaryScreen.WorkingArea;$form.Location=[Drawing.Point]::new($wa.Left+[int](($wa.Width-$form.Width)/2),$wa.Top+[int](($wa.Height-$form.Height)/2));$form.Activate()});[void]$form.ShowDialog();$form.Dispose()}
