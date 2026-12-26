# The clickable window. Click how you start the game: it finds the game on this PC, asks about multiboxing where
# that applies, helps with the two NVIDIA files, then runs Setup.ps1 (Check, Install) and the graphics card test.
# Setup.ps1 gets the same parameters you could type yourself; every line it prints is shown in the box.
# Started by "Clarity Setup.cmd". No program is installed, no shortcut is created, nothing is downloaded.
param([switch]$TestOnly)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Windows.Forms,System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()
# Anything that goes wrong while the window is built is shown, not lost with the minimised console.
trap{[void][Windows.Forms.MessageBox]::Show("Clarity Setup could not start.`r`n`r`n$($_.Exception.Message)",'Clarity');exit 1}
# This script sits in the package's Files folder; the documents and the command-line files are in folders beside it.
$pkgRoot=Split-Path $PSScriptRoot -Parent
$setup=Join-Path $PSScriptRoot 'Setup.ps1'
# Whose desktop this is: not this program's own account when it was started as another, administrator account.
. (Join-Path $PSScriptRoot 'Detection.ps1')
$script:desk=Get-DeskUser
$script:kind=$null;$script:target=$null;$script:extra=@();$script:winDir=$null;$script:ashDir=$null;$script:profiles=@();$script:multibox=$false;$script:offProgram=$null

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
    $d=$pkgRoot
    for($i=0;$i -lt 5 -and $d;$i++){if(Test-Path -LiteralPath (Join-Path $d $file)){return $d};$d=Split-Path $d -Parent}
}
# Folders below $roots (at most $depth levels down) that hold $file. Stops at $until, so a huge disk cannot hang it.
$script:skipDirs='windows','program files','program files (x86)','programdata','users','system volume information','recovery','perflogs','msocache','config.msi','appdata','node_modules','.git','temp','packages','microsoft','windowsapps'
function Search-Tree([string[]]$roots,[int]$depth,[string]$file,[datetime]$until){
    $hits=New-Object Collections.Generic.List[string]
    $queue=New-Object Collections.Generic.Queue[object]
    foreach($r in $roots){if($r -and [IO.Directory]::Exists($r)){$queue.Enqueue(@($r,0))}}
    while($queue.Count -and (Get-Date) -lt $until){
        $d,$n=$queue.Dequeue()
        if([IO.File]::Exists((Join-Path $d $file))){$hits.Add($d.TrimEnd('\'))}
        if($n -ge $depth){continue}
        try{foreach($s in [IO.Directory]::GetDirectories($d)){$leaf=[IO.Path]::GetFileName($s).ToLowerInvariant();if($script:skipDirs -notcontains $leaf -and !$leaf.StartsWith('$')){$queue.Enqueue(@($s,($n+1)))}}}catch{}
    }
    $hits
}
# Every folder on this PC that holds $file: what desktop and Start menu shortcuts start, then the usual places.
function Find-Installs([string]$file){
    $found=New-Object Collections.Generic.List[string]
    $add={param($d) if($d -and !@($found | Where-Object {$_ -ieq $d}).Count){$found.Add($d)}}
    try{
        $sh=New-Object -ComObject WScript.Shell
        $places=@(@('DesktopDirectory','CommonDesktopDirectory','StartMenu','CommonStartMenu' | ForEach-Object {[Environment]::GetFolderPath($_)})+$(if($script:desk.Other){@($script:desk.Desktop,(Join-Path $script:desk.Home 'AppData\Roaming\Microsoft\Windows\Start Menu'))}) | Where-Object {$_ -and (Test-Path -LiteralPath $_)} | Select-Object -Unique)
        foreach($l in @($places | ForEach-Object {Get-ChildItem -LiteralPath $_ -Filter '*.lnk' -Recurse -File -ErrorAction SilentlyContinue})){
            try{$t=$sh.CreateShortcut($l.FullName).TargetPath}catch{continue}
            if($t -and [IO.Path]::GetFileName($t) -ieq $file -and (Test-Path -LiteralPath $t)){& $add (Split-Path $t).TrimEnd('\')}
        }
    }catch{}
    $until=(Get-Date).AddSeconds(8)
    $drives=@([IO.DriveInfo]::GetDrives() | Where-Object {$_.DriveType -eq 'Fixed' -and $_.IsReady} | ForEach-Object {$_.RootDirectory.FullName})
    if($script:desk.Other){foreach($d in (Search-Tree @($script:desk.Home,$script:desk.Local) 3 $file $until)){& $add $d}}
    foreach($d in (Search-Tree @($env:USERPROFILE,$env:LOCALAPPDATA) 3 $file $until)){& $add $d}
    foreach($d in (Search-Tree @($env:ProgramFiles,${env:ProgramFiles(x86)}) 2 $file $until)){& $add $d}
    foreach($d in (Search-Tree $drives 4 $file $until)){& $add $d}
    $found
}
# A short list to pick one line from. Gives its number, or -1 when closed.
function Pick-One([string]$question,[string[]]$items){
    if($TestOnly){return 0}
    $f=New-Object Windows.Forms.Form;$f.Text='Clarity';$f.Font=$form.Font;$f.StartPosition='CenterParent';$f.FormBorderStyle='FixedDialog';$f.MaximizeBox=$false;$f.MinimizeBox=$false
    $f.ClientSize=New-Object Drawing.Size(660,300)
    $l=New-Object Windows.Forms.Label;$l.SetBounds(15,12,630,44);$l.Text=$question;$f.Controls.Add($l)
    $lb=New-Object Windows.Forms.ListBox;$lb.SetBounds(15,60,630,180);$lb.HorizontalScrollbar=$true;foreach($i in $items){[void]$lb.Items.Add($i)};$lb.SelectedIndex=0;$f.Controls.Add($lb)
    $lb.Add_DoubleClick({$this.FindForm().DialogResult='OK'})
    $ok=New-Object Windows.Forms.Button;$ok.SetBounds(445,252,95,34);$ok.Text='OK';$ok.DialogResult='OK';$f.Controls.Add($ok);$f.AcceptButton=$ok
    $no=New-Object Windows.Forms.Button;$no.SetBounds(550,252,95,34);$no.Text='Cancel';$no.DialogResult='Cancel';$f.Controls.Add($no);$f.CancelButton=$no
    $r=$f.ShowDialog($form);$i=$lb.SelectedIndex;$f.Dispose()
    if($r -eq 'OK'){$i}else{-1}
}
# The folder that holds $file: the one this package sits in, else found on this PC, else the one you point at.
function Find-Game([string]$file,[string]$what){
    $d=Find-Above $file;if($d){return $d}
    if($TestOnly){return}
    $hint.Text="Looking for $what on this PC...";$form.UseWaitCursor=$true;$form.Refresh()
    try{$found=@(Find-Installs $file)}finally{$form.UseWaitCursor=$false;$hint.Text=$hintText}
    if($found.Count -eq 1){return $found[0]}
    if($found.Count -gt 1){$i=Pick-One "$what is on this PC more than once. Which one do you play on?" $found;if($i -ge 0){return $found[$i]};return}
    [void][Windows.Forms.MessageBox]::Show("$what was not found on this PC. Choose the folder that holds $file.",'Clarity')
    Ask-Folder $file $file
}
function Ask-Folder([string]$what,[string]$file){
    if($TestOnly){return}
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
$version=$(try{if([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'manifest.json')) -match '"Version"\s*:\s*"([^"]+)"'){$Matches[1]}}catch{})
$form.Text="Clarity $version  |  Final Fantasy XI" -replace 'Clarity\s+\|','Clarity  |'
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
$null=ActionButton 'Retail' 25 172 134 {Choose 'Retail'}
$null=ActionButton 'Ashita' 169 172 134 {Choose 'Ashita'}
$null=ActionButton 'Windower' 313 172 134 {Choose 'Windower'}
$null=ActionButton 'HorizonXI' 457 172 134 {Choose 'HorizonXI'}
$null=ActionButton 'VanaCore' 601 172 134 {Choose 'VanaCore'}
$null=Widget Label 'Phoenix and most private servers start with Ashita. CatsEyeXI starts with VanaCore.' 25 212 710 22
$hintText='Click yours. Clarity finds the game and backs up every file it replaces. To take Clarity out again, click yours and choose Uninstall.'
$hint=Widget Label $hintText 25 240 440 44
$null=ActionButton 'Game not found?' 475 238 126 {
    $picked=Ask-Folder 'the program your game runs in (pol.exe, xiloader.exe or VanaCore.exe)' $null
    if($picked){$script:kind='Folder';$script:winDir=$null;$script:ashDir=$null;$script:profiles=@();$script:multibox=$false;$script:offProgram=$null;$off.Items.Clear();Fill-Choice '' @() $null;Use-Target $picked;Start-Flow}
}
$null=ActionButton 'Read me' 612 238 124 {Start-Process -FilePath notepad.exe -ArgumentList "`"$(Join-Path $pkgRoot 'Docs\README.md')`""}

$status=Widget Label '' 25 300 710 34;$status.Font=New-Object Drawing.Font('Segoe UI Semibold',14)
$detail=Widget Label '' 25 336 710 44
$null=Widget Label 'Game folder' 25 386 100 24
$folderBox=Widget TextBox '' 125 383 610 26;$folderBox.ReadOnly=$true
$choiceLabel=Widget Label '' 25 420 330 24
$choice=Widget ComboBox '' 25 446 330 28;$choice.DropDownStyle='DropDownList'
$offLabel=Widget Label 'Tick your alts: they run WITHOUT Clarity' 375 420 360 24
$off=Widget CheckedListBox '' 375 446 360 76;$off.CheckOnClick=$true
$bar=Widget ProgressBar '' 25 379 710 5;$bar.Visible=$false
$log=Widget TextBox '' 25 532 710 146;$log.Multiline=$true;$log.ReadOnly=$true;$log.ScrollBars='Vertical';$log.Font=New-Object Drawing.Font('Consolas',9)
$log.BackColor=[Drawing.Color]::FromArgb(246,248,250)
$linkLogs=Widget LinkLabel 'Something wrong? Save the logs for a problem report' 25 684 400 20
$linkLogs.Add_LinkClicked({
    if(!$script:target){[void][Windows.Forms.MessageBox]::Show('Click how you start the game first.','Clarity');return}
    $a="-Target `"$($script:target)`"";if($script:winDir){$a+=" -Windower `"$($script:winDir)`""}
    Start-Process -FilePath (Join-Path $pkgRoot 'Advanced\CollectLogs.cmd') -ArgumentList $a
})
$linkTerms=Widget LinkLabel 'Use at your own risk: disclaimer' 525 684 210 20;$linkTerms.TextAlign='TopRight'
$linkTerms.Add_LinkClicked({Start-Process -FilePath notepad.exe -ArgumentList "`"$(Join-Path $pkgRoot 'Docs\DISCLAIMER.md')`""})
$bInstall=ActionButton 'Install' 25 712 110 {Run-Install}
$bNvidia=ActionButton 'Add NVIDIA files' 143 712 150 {Add-NvidiaFiles}
$bTest=ActionButton 'Test graphics card' 301 712 150 {Run-GpuTest}
$bRestore=ActionButton 'Uninstall' 459 712 130 {Run-Restore}
$bOpen=ActionButton 'Open game folder' 597 712 138 {
    if(!$script:target){return}
    $starts=Join-Path $script:target 'FFXI-Clarity-multibox'
    Start-Process -FilePath explorer.exe -ArgumentList "`"$(if(@(Get-StartFiles).Count){$starts}else{$script:target})`""
}
function Set-Step([int]$n){$bar.Value=$n;$bar.Visible=($n -gt 0);$form.Refresh()}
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
# Ashita and Windower profiles that start different games: which one is this about? Its number, or -1.
function Pick-Profile([string]$what){
    if(@($script:profiles | ForEach-Object Folder | Sort-Object -Unique).Count -lt 2){return 0}
    Pick-One "Which $what do you play on with Clarity?" @($script:profiles | ForEach-Object {"$(Show-Name $_.Name)     ($($_.Folder))"})
}
function Choose($k){
    $script:kind=$k;$script:target=$null;$script:winDir=$null;$script:ashDir=$null;$script:profiles=@();$script:multibox=$false;$script:offProgram=$null;$script:extra=@($script:extra | Where-Object {$_ -eq '-SkipGpuCheck'});$off.Items.Clear();$folderBox.Text='';$bOpen.Text='Open game folder';$offLabel.Visible=$off.Visible=$false;Set-Step 0;Set-Status '' '';Show-Lines @()
    switch($k){
        'Retail'{
            $f=Get-RetailFolder
            if(!$f){$f=Find-Above 'pol.exe'}
            if(!$f){$f=Ask-Folder 'pol.exe (the PlayOnlineViewer folder)' 'pol.exe'}
            if(!$f){return}
            Fill-Choice '' @() $null;Use-Target $f
        }
        'Ashita'{
            $d=Find-Game 'Ashita-cli.exe' 'Ashita';if(!$d){return}
            $script:ashDir=$d;$script:profiles=@(Get-AshitaProfiles $d)
            if(!$script:profiles.Count){
                # No boot profile to read (a launcher writes it at start): the loader folder itself is enough.
                $b=Join-Path $d 'bootloader'
                if(!@(Get-ChildItem -LiteralPath $b -Filter '*.exe' -File -ErrorAction SilentlyContinue | Where-Object {$_.Name -match '^(xiloader.*|horizon-loader|phoenix-loader|pol)\.exe$'}).Count){throw "No working Ashita profile found in $d\config\boot. Start the game once from Ashita, then try again, or use Game not found?"}
                Fill-Choice '' @() $null;Use-Target $b
            }else{
                $i=Pick-Profile 'Ashita profile';if($i -lt 0){return}
                Fill-Choice 'Main account (Clarity on)' @($script:profiles | ForEach-Object Name) $script:profiles[$i].Name
                Sync-Profiles
            }
        }
        'Windower'{
            $d=Find-Game 'Windower.exe' 'Windower';if(!$d){return}
            if(!(Test-Path -LiteralPath (Join-Path $d 'settings.xml'))){throw "No settings.xml in $d. Start the Windower launcher once, close it, then try again."}
            $script:winDir=$d;$script:profiles=@(Get-WindowerProfiles $d)
            if(!$script:profiles.Count){throw "No Windower profile with a game that can be found. Open the Windower launcher, check the profile, then try again."}
            $i=Pick-Profile 'Windower profile';if($i -lt 0){return}
            Fill-Choice 'Main account (Clarity on)' @($script:profiles | ForEach-Object {Show-Name $_.Name}) (Show-Name $script:profiles[$i].Name)
            Sync-Profiles
        }
        'HorizonXI'{
            $d=Find-Above 'horizon-loader.exe'
            if(!$d){foreach($l in @($script:desk.Local,$env:LOCALAPPDATA | Select-Object -Unique)){$usual=Join-Path $l 'HorizonXI\Game\bootloader';if(!$d -and (Test-Path -LiteralPath (Join-Path $usual 'horizon-loader.exe'))){$d=$usual}}}
            if(!$d){$d=Find-Game 'horizon-loader.exe' 'HorizonXI'};if(!$d){return}
            Fill-Choice '' @() $null;Use-Target $d
        }
        'VanaCore'{
            $d=Find-Game 'VanaCore.exe' 'VanaCore';if(!$d){return}
            $inis=@(Get-ChildItem -LiteralPath $d -File -Filter 'vanacore.*.ini' | Where-Object {$_.Name -ne 'vanacore.example.ini' -and (Read-Ini $_.FullName 'graphics' 'renderer') -in $null,'','d3d8'} | ForEach-Object Name)
            if($inis.Count -gt 1){$i=Pick-One 'Which VanaCore profile do you play on with Clarity?' $inis;if($i -lt 0){return};Fill-Choice 'VanaCore profile (DirectX 8)' $inis $inis[$i]}else{Fill-Choice '' @() $null}
            Use-Target $d
        }
    }
    if(!$TestOnly){Start-Flow}
}
# Ashita and Windower: the main's game folder is the target; other profiles that start the same game can be ticked as alts.
function Sync-Profiles {
    $main=$script:profiles[$choice.SelectedIndex]
    $off.Items.Clear()
    foreach($p in $script:profiles){if($p -ne $main -and $p.Folder -eq $main.Folder -and $p.Name){[void]$off.Items.Add($p.Name)}}
    Use-Target $main.Folder
}
$choice.Add_SelectedIndexChanged({
    if($script:busy -or $choice.SelectedIndex -lt 0){return}
    try{
        if($script:kind -in 'Ashita','Windower'){Sync-Profiles}
        elseif($script:target){Set-Status "$($script:kind): ready" 'Another profile was chosen. Press Install.';Show-Lines @()}
    }catch{Set-Status 'Stopped' $_.Exception.Message}
})
# Grown from the small start size, the window is moved up so its buttons stay on the screen; on a screen that is
# too short for it, it gets the height that fits and a scroll bar.
function Fit-Screen($wa=[Windows.Forms.Screen]::FromControl($form).WorkingArea){
    if($form.Height -gt $wa.Height){$form.AutoScroll=$true;$form.ClientSize=[Drawing.Size]::new($large.Width+[Windows.Forms.SystemInformation]::VerticalScrollBarWidth,$large.Height);$form.Height=$wa.Height}
    $form.Top=[Math]::Max($wa.Top,[Math]::Min($form.Top,$wa.Bottom-$form.Height))
}
function Use-Target($folder){
    $script:busy=$true
    try{
        $script:target=$folder;$folderBox.Text=$folder
        $offLabel.Visible=$off.Visible=($script:multibox -and $off.Items.Count -gt 0)
        $form.ClientSize=$large;Fit-Screen
    }finally{$script:busy=$false}
    Set-Status "$($script:kind): ready" 'Press Install. Your current files are backed up first, and Uninstall puts them back.'
    Show-Lines @()
}
# The launcher itself, for games whose accounts are not profiles of the launcher (PlayOnline, CatsEyeXI).
function Get-AltLauncher([switch]$NoAsk) {
    if($script:kind -eq 'Retail'){return (Join-Path $script:target 'pol.exe')}
    if($script:kind -eq 'VanaCore'){
        $d=$script:target
        for($i=0;$i -lt 3 -and $d;$i++){$d=Split-Path $d -Parent;if($d){$l=@(Get-ChildItem -LiteralPath $d -Filter '*Launcher*.exe' -File -ErrorAction SilentlyContinue | Where-Object {$_.Name -notmatch 'Updat'});if($l.Count -eq 1){return $l[0].FullName}}}
    }
    if($TestOnly -or $NoAsk){return}
    $d=New-Object Windows.Forms.OpenFileDialog;$d.Title='Pick the program you start the game with (your launcher)';$d.Filter='Programs|*.exe'
    if($d.ShowDialog($form) -eq 'OK'){$d.FileName}
}
# After a launcher click found the game: installed already? Then the multiboxing question, the same for every launcher
# but HorizonXI, whose rules allow one account per player: there Clarity is installed for that one account.
function Start-Flow {
    if(@(Get-OpenBackups).Count){
        $a=[Windows.Forms.MessageBox]::Show("Clarity is already installed in`r`n$($script:target)`r`n`r`nYes: install it again (update, or change which accounts get Clarity).`r`nNo: uninstall it.`r`nCancel: leave it as it is.",'Clarity','YesNoCancel','Question')
        if($a -eq 'No'){Run-Restore;return}
        if($a -ne 'Yes'){Set-Status 'Clarity is installed here' 'Nothing was changed. Press Uninstall to take it out, or Install to install it again.';return}
    }
    if($script:kind -eq 'HorizonXI'){Run-Install -Ask;return}
    $a=[Windows.Forms.MessageBox]::Show("Game found:`r`n$($script:target)`r`n`r`nDo you play more than one account at the same time on this PC (multiboxing)?`r`n`r`nYes: you choose which accounts run without Clarity.`r`nNo: Clarity is installed now. Every file it replaces is backed up first, and Uninstall puts it all back.",'Clarity','YesNoCancel','Question')
    if($a -eq 'Cancel'){Set-Status "$($script:kind): nothing was changed" 'Click your launcher again when you are ready. (The Install button installs for one account, without the multiboxing choice.)';return}
    if($a -eq 'Yes'){
        if($off.Items.Count){
            $script:multibox=$true;$offLabel.Visible=$off.Visible=$true
            Set-Status 'Tick your alts, then press Install' 'Left: your main account, which gets Clarity. Right: tick every account that should run WITHOUT Clarity. Then press Install.'
            return
        }
        if($script:kind -in 'Ashita','Windower'){
            [void][Windows.Forms.MessageBox]::Show("Only one $($script:kind) profile starts this game.`r`n`r`nGive each account its own profile in $($script:kind), then click $($script:kind) here again and tick the alts.`r`n`r`nClarity is installed now for the profile you have.",'Clarity')
        }else{
            # No account profiles to tick: the alts are started from the launcher opened with Clarity off.
            $script:offProgram=Get-AltLauncher
            if(!$script:offProgram){Set-Status "$($script:kind): ready" 'Nothing was changed. Press Install when you are ready.';return}
        }
    }
    Run-Install
}
# The parameters for Setup.ps1, exactly as they could be typed after Check.cmd / Install.cmd.
function Get-SetupArgs {
    $a=@('-Target',$script:target)
    if($script:kind -eq 'Windower'){
        $a+=@('-Windower',$script:winDir)
        $names=@($off.CheckedItems | ForEach-Object {"$_"})
        if($names.Count){$a+=@('-OffProfile',(($names -join '|')+'|'))}
    }
    if($script:offProgram){$a+=@('-OffProgram',$script:offProgram)}
    if($script:kind -eq 'Ashita' -and $script:ashDir){
        $names=@($off.CheckedItems | ForEach-Object {"$_"})
        if($names.Count){$a+=@('-Ashita',$script:ashDir,'-OffProfile',(($names -join '|')+'|'))}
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
# ---------- the two NVIDIA files ----------
$nvidiaHelp=@(
    '--- The two NVIDIA files (Clarity is not allowed to include them) ---',
    'nvngx_dlss.dll: every game with DLSS has one in its folder. The free DLSS Swapper app also downloads it.',
    'nvngx_dlssnr.dll: RTX 20, 30 and 40 cards need the modified file from the RenoDX Discord (discord.com/invite/renodx).',
    '    RTX 50 cards run NVIDIA''s own file as well. More: github.com/jlrouzies-fr/DLSS5-Feeder and Read me, Requirements.',
    'Got them? Press Add NVIDIA files and pick them wherever they are. Clarity puts them in place and goes on.',
    '----------------------------------------------------------------------',
    '')
function Copy-Nvidia([string[]]$paths){
    $dep=Join-Path $PSScriptRoot 'Dependencies';[void][IO.Directory]::CreateDirectory($dep)
    foreach($p in $paths){Copy-Item -LiteralPath $p -Destination (Join-Path $dep ([IO.Path]::GetFileName($p).ToLowerInvariant())) -Force}
}
# Missing files that are already on this PC (Downloads, Desktop, Documents): offered, never taken unasked.
function Offer-FoundNvidia([string[]]$missing){
    $roots=@(@($script:desk.Downloads,$script:desk.Desktop,$script:desk.Documents,(Join-Path $env:USERPROFILE 'Downloads'),[Environment]::GetFolderPath('DesktopDirectory'),[Environment]::GetFolderPath('MyDocuments')) | Where-Object {$_} | Select-Object -Unique)
    $picked=@()
    foreach($m in $missing){
        $f=@(Search-Tree $roots 3 $m ((Get-Date).AddSeconds(5)) | ForEach-Object {Get-Item -LiteralPath (Join-Path $_ $m)} | Where-Object {$_.Length -gt 1MB -and !$_.FullName.StartsWith($PSScriptRoot,[StringComparison]::OrdinalIgnoreCase)} | Sort-Object LastWriteTime -Descending)
        if($f.Count){$picked+=$f[0].FullName}
    }
    if(!$picked.Count){return $false}
    if([Windows.Forms.MessageBox]::Show("Clarity needs NVIDIA's $($missing -join ' and '). Found on this PC:`r`n`r`n$($picked -join "`r`n")`r`n`r`nUse $(if($picked.Count -gt 1){'them'}else{'it'})?",'Clarity','YesNo','Question') -ne 'Yes'){return $false}
    Copy-Nvidia $picked
    $true
}
function Add-NvidiaFiles {
    $d=New-Object Windows.Forms.OpenFileDialog
    $d.Title='Pick nvngx_dlss.dll and nvngx_dlssnr.dll (hold Ctrl to pick both)';$d.Multiselect=$true;$d.Filter='NVIDIA files (nvngx_dlss.dll, nvngx_dlssnr.dll)|nvngx_dlss.dll;nvngx_dlssnr.dll|All files|*.*'
    if($d.ShowDialog($form) -ne 'OK'){return}
    $good=@($d.FileNames | Where-Object {[IO.Path]::GetFileName($_) -in 'nvngx_dlss.dll','nvngx_dlssnr.dll'})
    if(!$good.Count){[void][Windows.Forms.MessageBox]::Show('Those are not the two files. They are named nvngx_dlss.dll and nvngx_dlssnr.dll.','Clarity');return}
    Copy-Nvidia $good
    if($script:target){Run-Install -Ask}
    else{[void][Windows.Forms.MessageBox]::Show("Added: $(($good | ForEach-Object {[IO.Path]::GetFileName($_)}) -join ', ').`r`n`r`nNow click how you start the game.",'Clarity')}
}

# ---------- check, install, test ----------
# Shows what Check found, in plain words. True when Install can go ahead.
function Show-Check($r){
    $needed=@($r.Lines -match '^NEEDED:')
    $missing=@($needed | ForEach-Object {if($_ -match 'Supply Dependencies\\(nvngx_\w+\.dll)'){$Matches[1]}})
    if($missing.Count){
        if(!$TestOnly -and (Offer-FoundNvidia $missing)){return (Show-Check (Invoke-Setup 'Check' (Get-SetupArgs)))}
        Show-Lines ($nvidiaHelp+$r.Lines)
        Set-Status "Missing: $($missing -join ' and ')" 'Nothing was changed. These come from NVIDIA; where to get them is in the box below. Then press Add NVIDIA files and pick them.'
        return $false
    }
    if($needed -match "NVIDIA's original build"){
        Show-Lines ($nvidiaHelp+$r.Lines)
        Set-Status 'Wrong nvngx_dlssnr.dll for this graphics card' 'Nothing was changed. RTX 20, 30 and 40 cards need the modified file (see the box below). Get it, then press Add NVIDIA files.'
        return $false
    }
    Show-Lines $r.Lines
    if($needed -match 'needs an NVIDIA RTX graphics card'){Set-Status 'This PC has no NVIDIA RTX graphics card' 'Nothing was changed. DLSS runs on RTX cards only (RTX 20 series or newer).';return $false}
    if($needed -match 'different 3D sizes'){Set-Status 'Your Windower accounts use different window sizes' 'Nothing was changed. Clarity runs on one size: click Windower again, answer Yes, and tick the smaller accounts as alts.';return $false}
    if($needed.Count){Set-Status "$($needed.Count) thing$(if($needed.Count -gt 1){'s'}) to fix first" 'Nothing was changed. The NEEDED lines below say what to do. Then press Install.';return $false}
    if($r.Failed -or !($r.Lines -match '^File prerequisites passed')){Set-Status 'Check stopped' 'Nothing was changed. The reason is in the box below.';return $false}
    $true
}
# Check, Install, then the graphics card test, in one go. -Ask: one question first (not a press on the Install button).
function Run-Install([switch]$Ask,[switch]$NoTest){
    try{Run-InstallSteps -Ask:$Ask -NoTest:$NoTest}finally{if($bar.Value -lt 100){Set-Step 0}}
}
function Test-Admin {[Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)}
function Run-InstallSteps([switch]$Ask,[switch]$NoTest){
    if(!$script:target){throw 'Click how you start the game first.'}
    # An open game keeps its files locked: wait for it here instead of failing half way.
    while(!$TestOnly -and @(Get-Process pol,xiloader*,phoenix-loader,horizon-loader,dlss5-feed-host64,Windower,VanaCore -ErrorAction SilentlyContinue).Count){
        if([Windows.Forms.MessageBox]::Show("The game, PlayOnline, Windower or Clarity's helper window is still open.`r`n`r`nClose it, then press Retry.",'Clarity','RetryCancel','Warning') -ne 'Retry'){
            Set-Status 'Close the game first' 'Nothing was changed. Close the game and its launcher, then press Install.';return
        }
    }
    Set-Step 15;Set-Status 'Checking...' ''
    if(!(Show-Check (Invoke-Setup 'Check' (Get-SetupArgs)))){return}
    if($Ask -and [Windows.Forms.MessageBox]::Show("Game found:`r`n$($script:target)`r`n`r`nInstall Clarity now?`r`n`r`nEvery file it replaces is backed up first, and Uninstall puts it all back.",'Clarity','YesNo','Question') -ne 'Yes'){
        Set-Status 'Ready to install' 'Nothing was changed. Press Install when you are ready.';return
    }
    Set-Step 45;Set-Status 'Installing...' 'This takes a few seconds.'
    $since=(Get-Date).AddSeconds(-2)
    $r=Invoke-Setup 'Install' (Get-SetupArgs)
    Show-Lines $r.Lines
    if(!@($r.Lines -match '^Installed\. Backup: ').Count){
        if($r.Lines -match 'Close all FFXI'){Set-Status 'Close the game first' 'Nothing was changed. The game, PlayOnline, Windower or the helper window is still open. Close them, then press Install.'}
        elseif(($r.Lines -match 'does not let this program write|is denied|UnauthorizedAccess') -and !(Test-Admin)){
            Set-Status 'Windows needs administrator rights for this folder' 'Nothing was changed. Start Clarity Setup as administrator and install again.'
            if(!$TestOnly -and [Windows.Forms.MessageBox]::Show("Windows only lets an administrator change this game folder:`r`n$($script:target)`r`n`r`nStart Clarity Setup again as administrator now? Then click your launcher once more.",'Clarity','YesNo','Question') -eq 'Yes'){
                try{Start-Process -FilePath "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -Verb RunAs -ArgumentList "-NoProfile -STA -ExecutionPolicy Bypass -File `"$PSCommandPath`"";$form.Close()}catch{}
            }
        }
        else{Set-Status 'Not installed' 'Nothing was changed. The reason is in the box below.'}
        return
    }
    # Start files of an earlier install for accounts that are set up differently now would start them the old way: taken out,
    # together with desktop shortcuts of ours that pointed at them. (Uninstall copes with a start file that is gone.)
    foreach($old in @(Get-StartFiles | Where-Object {$_.LastWriteTime -lt $since -and $_.Name -match '^Start .+ - Clarity (on|off)\.cmd$'})){try{Remove-Item -LiteralPath $old.FullName -Force}catch{}}
    try{Remove-DesktopIcons -OnlyBroken}catch{}
    $starts=@(Get-StartFiles | Where-Object {$_.LastWriteTime -ge $since})
    $how=$(if(!$starts.Count){'Start the game the way you always do.'}elseif($starts | Where-Object {$_.Name -like '* - Clarity on.cmd'}){'Start your accounts with the Start files (press Open start files).'}else{'Start your alts with the Clarity off Start files (press Open start files), and your main the way you always do.'})
    if($starts.Count){$bOpen.Text='Open start files'}
    Set-Step 75
    # Clarity is installed at this point: a test that cannot run must not read as a failed installation.
    $result=$(if($NoTest){'skipped'}else{try{Run-GpuTest}catch{Set-Status 'Clarity is installed, but the graphics card test could not run' "$($_.Exception.Message) Press Test graphics card to try again. $how";'error'}})
    if($result -eq 'pass'){Set-Step 100;Set-Status 'All done' "Clarity is installed and your graphics card passed the test. $how"}
    elseif($result -eq 'skipped'){Set-Step 100;Set-Status 'Clarity installed' $how}
    if($result -eq 'pass' -and !$TestOnly){Show-Finish $starts}
}
# The start files Install wrote into the game folder (Windower accounts, and alts that run without Clarity).
function Get-StartFiles {
    if(!$script:target){return}
    Get-ChildItem -LiteralPath (Join-Path $script:target 'FFXI-Clarity-multibox') -Filter 'Start *.cmd' -File -ErrorAction SilentlyContinue | Sort-Object Name
}
# What starts the main account: Windower's key-blocking start file, the Ashita profile, or the launcher itself.
function Get-MainStart($starts){
    if($script:kind -eq 'Windower'){
        $on=@($starts | Where-Object {$_.Name -like '* - Clarity on.cmd'});if(!$on.Count){return}
        $main=$(if($choice.SelectedIndex -ge 0 -and $script:profiles.Count){$safe=("$($script:profiles[$choice.SelectedIndex].Name)" -replace '[\\/:*?"<>|&^!%(),;=''`\x00-\x1F]','_').Trim();if(!$safe){$safe='default profile'};"Start $safe - Clarity on.cmd"})   # the file name as Setup.ps1 writes it
        $f=@(@($on | Where-Object {$_.Name -eq $main})+$on)[0]
        return @{Name=($f.BaseName -replace '^Start ','');Target=$f.FullName;Args='';Dir=$f.DirectoryName;Icon=(Join-Path $script:winDir 'Windower.exe')}
    }
    if($script:kind -eq 'Ashita'){
        if(!$script:ashDir -or !$script:profiles.Count -or $choice.SelectedIndex -lt 0){return}
        $n=$script:profiles[$choice.SelectedIndex].Name;$e=Join-Path $script:ashDir 'Ashita-cli.exe'
        return @{Name="$n - Clarity on";Target=$e;Args="`"$n.ini`"";Dir=$script:ashDir;Icon=$e}
    }
    $e=Get-AltLauncher -NoAsk
    if($e -and (Test-Path -LiteralPath $e)){
        $n=[IO.Path]::GetFileNameWithoutExtension($e);if($n -ieq 'pol'){$n='PlayOnline'}
        @{Name="$n - Clarity on";Target=$e;Args='';Dir=(Split-Path $e);Icon=$e}
    }
}
# Everything a desktop shortcut can be made for: the main account first, then the other start files.
function Get-Shortcuts($starts){
    $main=Get-MainStart $starts;if($main){$main}
    $icon=$(if($script:winDir){Join-Path $script:winDir 'Windower.exe'}elseif($script:ashDir){Join-Path $script:ashDir 'Ashita-cli.exe'}elseif($script:offProgram){$script:offProgram})
    foreach($f in $starts){if(!$main -or $f.FullName -ne $main.Target){@{Name=($f.BaseName -replace '^Start ','');Target=$f.FullName;Args='';Dir=$f.DirectoryName;Icon=$icon}}}
}
function Add-DesktopIcons($items,[string]$desk=$script:desk.Desktop){
    $sh=New-Object -ComObject WScript.Shell
    foreach($i in $items){
        $l=$sh.CreateShortcut((Join-Path $desk "FFXI $($i.Name -replace '[\\/:*?"<>|]','_').lnk"))
        $l.TargetPath=$i.Target;$l.Arguments=$i.Args;$l.WorkingDirectory=$i.Dir;$l.Description="Clarity Setup: $($script:target)"
        if($i.Target -like '*.cmd'){$l.WindowStyle=7}
        if($i.Icon -and (Test-Path -LiteralPath $i.Icon)){$l.IconLocation="$($i.Icon),0"}
        $l.Save()
    }
}
# Uninstall takes the shortcuts away again: only the ones this window made for this game folder.
function Remove-DesktopIcons([string]$desk=$script:desk.Desktop,[switch]$OnlyBroken){
    $sh=New-Object -ComObject WScript.Shell;$mark="Clarity Setup: $($script:target)"
    foreach($l in @(Get-ChildItem -LiteralPath $desk -Filter 'FFXI *.lnk' -File -ErrorAction SilentlyContinue)){
        try{$k=$sh.CreateShortcut($l.FullName);if($k.Description -ieq $mark -and (!$OnlyBroken -or !(Test-Path -LiteralPath $k.TargetPath))){Remove-Item -LiteralPath $l.FullName -Force}}catch{}
    }
}
# The last page: what was written, a desktop shortcut if you want one, and starting the game right away.
function Show-Finish($starts){
    $items=@(Get-Shortcuts $starts);$main=Get-MainStart $starts
    $text='Clarity is installed and your graphics card passed the test.'
    if($starts.Count){
        $text+="`r`n`r`nStart files written for your accounts:`r`n$(($starts | ForEach-Object {'    '+$_.BaseName}) -join "`r`n")`r`nStart those accounts with them from now on."
        if($script:kind -eq 'Windower'){$text+=' Started from the Windower launcher, Clarity still runs, but Windower console text and key binds can reach the game.'}
        if($script:offProgram){$text+="`r`n`r`nFor your alts: close your launcher, open it with the Clarity off start file and start the alts from it. Then close it, open it the way you always do, and start your main. An alt that still opens a DLSS 5 Feed host window is running WITH Clarity: its launcher was not opened with the start file."}
        elseif($starts | Where-Object {$_.Name -like '* - Clarity off.cmd'}){$text+=' An alt started any other way runs WITH Clarity.'}
    }else{$text+="`r`n`r`nStart the game the way you always do. A second window, DLSS 5 Feed host, opens beside it: that is Clarity working."}
    $f=New-Object Windows.Forms.Form;$f.Text='Clarity is installed';$f.Font=$form.Font;$f.StartPosition='CenterParent';$f.FormBorderStyle='FixedDialog';$f.MaximizeBox=$false;$f.MinimizeBox=$false;$f.BackColor=[Drawing.Color]::White
    $l=New-Object Windows.Forms.Label;$l.SetBounds(18,14,584,10);$l.MaximumSize=New-Object Drawing.Size(584,0);$l.AutoSize=$true;$l.Text=$text;$f.Controls.Add($l)
    $y=$l.PreferredHeight+30;$cIcon=$null;$cStart=$null
    if($items.Count){
        $cIcon=New-Object Windows.Forms.CheckBox;$cIcon.SetBounds(18,$y,584,26);$cIcon.Checked=$true
        $cIcon.Text=$(if($items.Count -gt 1){"Put $($items.Count) shortcuts on my desktop:"}else{"Put a shortcut on my desktop: FFXI $($items[0].Name)"});$f.Controls.Add($cIcon);$y+=28
        if($items.Count -gt 1){$n=New-Object Windows.Forms.Label;$n.SetBounds(38,$y,564,(20*$items.Count));$n.Text=($items | ForEach-Object {"FFXI $($_.Name)"}) -join "`r`n";$n.ForeColor=[Drawing.Color]::DimGray;$f.Controls.Add($n);$y+=20*$items.Count+6}
    }
    if($main){$cStart=New-Object Windows.Forms.CheckBox;$cStart.SetBounds(18,$y,584,26);$cStart.Checked=$true;$cStart.Text="Start the game now ($($main.Name))";$f.Controls.Add($cStart);$y+=30}
    $ok=New-Object Windows.Forms.Button;$ok.SetBounds(492,($y+8),110,36);$ok.Text='Finish';$ok.DialogResult='OK';$ok.FlatStyle='Flat';$ok.BackColor=[Drawing.Color]::FromArgb(21,65,91);$ok.ForeColor=[Drawing.Color]::White;$f.Controls.Add($ok);$f.AcceptButton=$ok
    $f.ClientSize=New-Object Drawing.Size(620,($y+58))
    $r=$f.ShowDialog($form);$wantIcon=($cIcon -and $cIcon.Checked);$wantStart=($cStart -and $cStart.Checked);$f.Dispose()
    if($r -ne 'OK'){return}
    if($wantIcon){Add-DesktopIcons $items;$detail.Text+=$(if($items.Count -gt 1){' The shortcuts are on your desktop.'}else{' The shortcut is on your desktop.'})}
    if($wantStart){try{if($main.Args){Start-Process -FilePath $main.Target -ArgumentList $main.Args -WorkingDirectory $main.Dir}else{Start-Process -FilePath $main.Target -WorkingDirectory $main.Dir}}catch{[void][Windows.Forms.MessageBox]::Show("The game could not be started from here: $($_.Exception.Message)`r`n`r`nStart it the way you always do.",'Clarity')}}
}
function Run-GpuTest {
    if(!$script:target){throw 'Click how you start the game first.'}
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
    if($pass -and $neural){Set-Status 'Graphics card test passed' 'All frames evaluated and the DLSS 5 neural model was created. You can start the game.';'pass'}
    elseif($pass){Set-Status 'Installed, but the DLSS 5 neural model did not start' 'DLSS itself works. This is usually the wrong nvngx_dlssnr.dll for this card: get the one for your card (Read me, Requirements), press Add NVIDIA files, then Install.';'neural'}
    else{Set-Status 'Installed, but the graphics card test failed' 'This points at the graphics card, its driver or the two NVIDIA files. See Read me, Troubleshooting. Uninstall puts your files back.';'fail'}
}
# Backups of this game folder that have not been put back yet (Restore marks a finished one), newest first.
function Get-OpenBackups {
    @(Get-ChildItem -LiteralPath $script:target -Directory -Filter 'FFXI-Clarity-backup-*' -ErrorAction SilentlyContinue |
        Where-Object {(Test-Path -LiteralPath (Join-Path $_.FullName 'receipt.json')) -and !(Test-Path -LiteralPath (Join-Path $_.FullName 'restored.txt'))} | Sort-Object CreationTime -Descending)
}
function Run-Restore([switch]$NoQuestion) {
    if(!$script:target){throw 'Click how you start the game first.'}
    $backups=Get-OpenBackups
    if(!$backups.Count){throw 'Clarity is not installed in this game folder: there is nothing to uninstall.'}
    $what=$(if($backups.Count -gt 1){"Uninstall Clarity? Install was run $($backups.Count) times here; all of them are taken out, newest first."}else{"Uninstall Clarity (installed $($backups[0].CreationTime.ToString('g')))?"})
    if(!$NoQuestion -and [Windows.Forms.MessageBox]::Show("$what`r`n`r`nYour files from before are put back. Close the game first.`r`n`r`n$(($backups | ForEach-Object FullName) -join "`r`n")",'Clarity','YesNo','Question','Button2') -ne 'Yes'){return}
    Set-Status 'Uninstalling...' ''
    $all=@();$ok=$true;$done=0
    foreach($b in $backups){
        $r=Invoke-Setup 'Restore' @('-Target',$script:target,'-Backup',$b.FullName)
        $all+=@($r.Lines | Where-Object {$_ -notmatch '^NOTE: Install was run more than once'})
        if(!(Test-Path -LiteralPath (Join-Path $b.FullName 'restored.txt'))){$ok=$false;break}
        $done++
    }
    Show-Lines $all
    if($ok){try{Remove-DesktopIcons}catch{};$bOpen.Text='Open game folder';Set-Status 'Clarity uninstalled' 'Your files from before the installation are back.'}
    elseif($all -match 'stopped without writes|Backup belongs to another folder|Backup hash mismatch|Close FFXI'){Set-Status 'Uninstall stopped' $(if($done){"$done of $($backups.Count) installation runs were taken out; the next one changed nothing. The reason is in the box below; fix it and press Uninstall again."}else{'This step changed nothing. The reason is in the box below; fix it and press Uninstall again.'})}
    else{Set-Status 'Uninstall did not finish' 'Some files may already be back. The reason is in the box below; fix it and press Uninstall again.'}
}
if($script:desk.Other){Show-Lines @("This window runs as the administrator account $env:USERNAME, not as $($script:desk.Name).","The game is looked for in the folders of $($script:desk.Name) as well, and a desktop shortcut goes on the desktop of $($script:desk.Name).")}
if((Split-Path $pkgRoot -Leaf) -like '*-TEST-ONLY'){$form.Text+=' | LOCAL TEST'}
if(!$TestOnly){$form.Add_Shown({$form.WindowState='Normal';$wa=[Windows.Forms.Screen]::PrimaryScreen.WorkingArea;$form.Location=[Drawing.Point]::new($wa.Left+[int](($wa.Width-$form.Width)/2),$wa.Top+[int](($wa.Height-$form.Height)/2));$form.Activate()});[void]$form.ShowDialog();$form.Dispose()}
