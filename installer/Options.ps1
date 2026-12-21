function Get-SetupBackups($entries){
    $roots=@{}
    foreach($entry in $entries){
        $root=Split-Path $entry.Game
        if(!$roots[$root]){$roots[$root]=$entry.Kind+' / '+$entry.Name}
        elseif($roots[$root] -notmatch 'shared folder'){$roots[$root]=$entry.Kind+' / '+(Split-Path (Split-Path $entry.Path) -Leaf)+' (shared folder)'}
    }
    foreach($root in $roots.Keys){
        foreach($d in (Get-ChildItem -LiteralPath $root -Directory -Filter 'FFXI-Clarity-backup-*' -ErrorAction SilentlyContinue)){
            try{
                $receipt=Get-Item -LiteralPath "$($d.FullName)\receipt.json" -ErrorAction Stop
                $data=Get-Content -LiteralPath $receipt.FullName -Raw|ConvertFrom-Json
                if($data.Target -ne $root -or !$data.Files){continue}
                [pscustomobject]@{Title=($receipt.LastWriteTime.ToString('yyyy-MM-dd  HH:mm')+'    '+$roots[$root]+'    v'+$data.Version);Date=$receipt.LastWriteTime;Root=$root;Backup=$d.FullName}
            }catch{continue}
        }
    }
}
function Get-OptionsForm {
    $window=New-Object Windows.Forms.Form
    $window.Icon=$form.Icon
    $window.Text='Clarity Setup  |  Options'
    $window.Font=$form.Font
    $window.ClientSize=New-Object Drawing.Size(730,500)
    $window.StartPosition='CenterParent'
    $window.FormBorderStyle='FixedDialog'
    $window.MaximizeBox=$false
    $window.MinimizeBox=$false
    $window.BackColor=[Drawing.Color]::White
    $tabs=New-Object Windows.Forms.TabControl
    $tabs.SetBounds(15,15,700,415)
    $tabs.Padding=New-Object Drawing.Point(16,9)
    $window.Controls.Add($tabs)
    function Item($type,$text,$x,$y,$w,$h=42){
        $c=New-Object "Windows.Forms.$type"
        $c.Text=$text
        $c.SetBounds($x,$y,$w,$h)
        if($type -eq 'Button'){
            $c.BackColor=[Drawing.Color]::FromArgb(21,65,91)
            $c.ForeColor=[Drawing.Color]::White
            $c.FlatStyle='Flat'
        }
        $page.Controls.Add($c)
        $c
    }
    function Page($name,$title){
        $page=New-Object Windows.Forms.TabPage
        $page.Text=$name
        $page.BackColor=[Drawing.Color]::White
        $tabs.TabPages.Add($page)
        $head=Item Label $title 20 18 650 38
        $head.Font=New-Object Drawing.Font('Segoe UI Semibold',15)
        $page
    }
    $page=Page 'Multibox' 'How many accounts do you play?'
    $many=Item RadioButton 'Multiple accounts' 22 65 640 30
    $many.Checked=$multi.Checked
    $null=Item Label 'Start your main normally. To play without effects on other accounts, create an OFF shortcut in Shortcuts and reuse it for each extra account.' 44 101 610 75
    $single=Item RadioButton 'One account' 22 183 640 30
    $single.Checked=!$multi.Checked
    $null=Item Label 'Keep using your usual launcher. Setup does not create desktop shortcuts.' 44 221 605 55
    $null=Item Label 'This choice applies to installs during this session. For different profiles or named desktop shortcuts, open the Shortcuts tab.' 22 290 640 70
    $page=Page 'Shortcuts' 'Create a shortcut for any installed profile'
    $null=Item Label 'Choose a saved profile, give it a name and choose whether Clarity runs. Repeat for as many shortcuts as you want. Sign in to the account when the game opens.' 22 62 640 65
    $profileList=Item ComboBox '' 22 135 645 32
    $profileList.DropDownStyle='DropDownList'
    $profileList.Name='Profiles'
    $null=Item Label 'Shortcut name (for example, Healer creates Clarity Healer - OFF)' 22 183 640 26
    $aliasBox=Item TextBox '' 22 212 645 30
    $aliasBox.Name='Alias'
    $enabled=Item RadioButton 'ON   Enhanced graphics' 22 255 285 35
    $enabled.Name='EnabledMode'
    $disabled=Item RadioButton 'OFF   No Clarity effects' 324 255 325 35
    $disabled.Checked=$true
    $create=Item Button 'Create desktop shortcut' 22 308 245 40
    $create.Add_Click({
        try{
            $page=$this.Parent
            $list=$page.Controls['Profiles']
            if(!$list.Enabled -or $list.SelectedIndex -lt 0){throw 'Choose an installed profile.'}
            $entry=$list.Tag[$list.SelectedIndex]
            $aliasText=$page.Controls['Alias'].Text.Trim()
            if(!$aliasText -or $aliasText.Length -gt 70 -or $aliasText.IndexOfAny([IO.Path]::GetInvalidFileNameChars()) -ge 0){throw 'Enter a short name without special filename characters.'}
            $root=Split-Path $entry.Game
            if((Resolve-Game $entry.Path $entry.Profile) -ne $entry.Game){throw 'The selected profile changed. Reopen Options.'}
            $mode=if($page.Controls['EnabledMode'].Checked){'ON'}else{'OFF'}
            if([Windows.Forms.MessageBox]::Show("Add Clarity $aliasText - $mode to your desktop for $($entry.Name)?",'Create shortcut','YesNo','Question','Button2') -ne 'Yes'){return}
            $dest=New-GameLink ([Environment]::GetFolderPath('DesktopDirectory')) $root $entry.Path $entry.Profile (!$page.Controls['EnabledMode'].Checked) $aliasText -NoReplace
            [void][Windows.Forms.MessageBox]::Show("Created $dest",'Clarity')
        }catch{[void][Windows.Forms.MessageBox]::Show($_.Exception.Message,'Shortcuts')}
    })
    $page=Page 'NVIDIA files' 'When do I need NVIDIA files?'
    $null=Item Label 'Setup searches local installations and Downloads, then downloads missing files when a verified build is available for your GPU. Manual import is optional.' 22 65 645 70
    $null=Item Label 'The two files are nvngx_dlss.dll and nvngx_dlssnr.dll. Keep both in one folder. The package README explains which versions work with your graphics card.' 22 144 645 65
    $null=Item Label 'Choose their folder to copy both files into this installer for future installs. This does not update your graphics driver or change a running game.' 22 221 640 65
    $import=Item Button 'Choose folder and import' 22 306 250 40
    $import.Add_Click({
        try{
            $dialog=New-Object Windows.Forms.FolderBrowserDialog
            $dialog.Description='Select the folder containing both NVIDIA runtime files.'
            $dialog.ShowNewFolderButton=$false
            if($dialog.ShowDialog() -ne 'OK'){return}
            $files=@('nvngx_dlss.dll','nvngx_dlssnr.dll')
            foreach($n in $files){
                $from=Join-Path $dialog.SelectedPath $n
                $to="$PSScriptRoot\Dependencies\$n"
                if(![IO.File]::Exists($from)){throw "Missing $n. Both files must be in the selected folder."}
                if([IO.File]::Exists($to) -and (Get-FileHash -LiteralPath $from).Hash -ne (Get-FileHash -LiteralPath $to).Hash){throw "A different $n is already in the package. Nothing was replaced."}
            }
            foreach($n in $files){
                $to="$PSScriptRoot\Dependencies\$n"
                if(![IO.File]::Exists($to)){[IO.File]::Copy((Join-Path $dialog.SelectedPath $n),$to,$false)}
            }
            [void][Windows.Forms.MessageBox]::Show('Both files are in the package. Setup will check compatibility during installation.','NVIDIA files')
        }catch{[void][Windows.Forms.MessageBox]::Show($_.Exception.Message,'NVIDIA files')}
    })
    $page=Page 'Restore' 'Undo a Clarity installation'
    $null=Item Label 'Choose a backup below. Restore returns files to their previous versions and moves files added by Clarity out of the game folder. Desktop shortcuts stay in place.' 22 63 645 68
    $null=Item Label 'Close the game first. Start with the newest backup for that installation. Setup checks for changed files before restoring.' 22 137 645 55
    $backups=Item ComboBox '' 22 202 645 32
    $backups.Name='Backups'
    $backups.DropDownStyle='DropDownList'
    $location=Item Label 'Select a backup to see its game folder.' 22 250 645 55
    $location.Name='Location'
    $backups.Add_SelectedIndexChanged({if($this.SelectedIndex -ge 0){$this.Parent.Controls['Location'].Text=$this.Tag[$this.SelectedIndex].Root}})
    $undo=Item Button 'Review restore' 22 314 220 40
    $undo.Name='Undo'
    $undo.Add_Click({
        try{
            $list=$this.Parent.Controls['Backups']
            if($list.SelectedIndex -lt 0){throw 'Choose a backup first.'}
            $choice=$list.Tag[$list.SelectedIndex]
            if([Windows.Forms.MessageBox]::Show("Restore $($choice.Title) in $($choice.Root)?",'Confirm restore','YesNo','Question','Button2') -ne 'Yes'){return}
            $result=& "$PSScriptRoot\Setup.ps1" -Action Restore -Target $choice.Root -Backup $choice.Backup
            [void][Windows.Forms.MessageBox]::Show(($result -join [Environment]::NewLine),'Restore complete')
            $this.FindForm().Close()
        }catch{[void][Windows.Forms.MessageBox]::Show($_.Exception.Message,'Restore')}
    })
    $tabs.Add_SelectedIndexChanged({
        if($this.SelectedTab.Text -notin 'Restore','Shortcuts'){return}
        try{
            $this.UseWaitCursor=$true
            $entries=@(Get-ClientCatalog)
            if($script:extraRoot){$entries+=@(Get-ClientCatalog -Roots @($script:extraRoot))}
            $page=$this.SelectedTab
            if($page.Text -eq 'Restore'){
                $list=$page.Controls['Backups']
                $list.Items.Clear()
                $list.Tag=@(Get-SetupBackups $entries|Sort-Object Date -Descending)
                foreach($item in $list.Tag){[void]$list.Items.Add($item.Title)}
                $page.Controls['Undo'].Enabled=($list.Items.Count -gt 0)
                $page.Controls['Location'].Text=if($list.Items.Count){'Select a backup to see its game folder.'}else{'No backups found. Use Scan folder on the home screen for another library.'}
            }else{
                $list=$page.Controls['Profiles']
                $list.Items.Clear()
                $list.Tag=@($entries|Where-Object {[IO.File]::Exists((Join-Path (Split-Path $_.Game) 'FFXI-Clarity-multibox\ClarityOff.exe'))}|Sort-Object Path,Profile -Unique)
                foreach($item in $list.Tag){[void]$list.Items.Add("$($item.Kind)   /   $($item.Name)")}
                if($list.Items.Count){$list.Enabled=$true;$list.SelectedIndex=0}else{[void]$list.Items.Add('Install Clarity on a profile first.');$list.SelectedIndex=0;$list.Enabled=$false}
            }
        }catch{[void][Windows.Forms.MessageBox]::Show($_.Exception.Message,'Clarity')}finally{$this.UseWaitCursor=$false}
    })
    $page=$window
    $done=Item Button 'Done' 553 442 160 40
    $done.DialogResult='OK'
    $window.AcceptButton=$done
    $window.Tag=$many
    $window
}




