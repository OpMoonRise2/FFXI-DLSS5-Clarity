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
# The name the shortcut will get, shown while the player types or switches between ON and OFF.
function Update-ShortcutPreview($page){
    $mode=if($page.Controls['EnabledMode'].Checked){'ON'}else{'OFF'}
    $page.Controls['Preview'].Text="Name on your desktop:  Clarity $($page.Controls['Alias'].Text.Trim()) - $mode"
}
# Fills the tab that was just opened: installed profiles on Shortcuts, backups on Restore.
function Update-OptionsTab($tabs){
    if($tabs.SelectedTab.Text -notin 'Restore','Shortcuts'){return}
    try{
        $tabs.UseWaitCursor=$true
        $entries=@(Get-ClientCatalog)
        if($script:extraRoot){$entries+=@(Get-ClientCatalog -Roots @($script:extraRoot))}
        $page=$tabs.SelectedTab
        if($page.Text -eq 'Restore'){
            $list=$page.Controls['Backups']
            $list.Items.Clear()
            $list.Tag=@(Get-SetupBackups $entries|Sort-Object Date -Descending)
            foreach($item in $list.Tag){[void]$list.Items.Add($item.Title)}
            $page.Controls['Undo'].Enabled=($list.Items.Count -gt 0)
            $page.Controls['Location'].Text=if($list.Items.Count){'Pick a backup to see its game folder.'}else{'No backups found. If your game is in an unusual place, close Options, click Game not found? and pick that folder.'}
        }else{
            $list=$page.Controls['Profiles']
            $list.Items.Clear()
            $installed=@($entries|Where-Object {[IO.File]::Exists((Join-Path (Split-Path $_.Game) 'FFXI-Clarity-multibox\ClarityOff.exe'))}|Sort-Object Path,Profile -Unique)
            $list.Tag=@($installed|Where-Object {!(Test-LauncherOnly $_.Path $_.Profile)})
            foreach($item in $list.Tag){[void]$list.Items.Add("$($item.Kind)   /   $($item.Name)")}
            if($list.Items.Count){$list.Enabled=$true;$list.SelectedIndex=0}else{[void]$list.Items.Add($(if($installed.Count){'Start VanaCore from its own launcher. It can''t have a shortcut here.'}else{'Install Clarity first.'}));$list.SelectedIndex=0;$list.Enabled=$false}
        }
    }catch{[void][Windows.Forms.MessageBox]::Show($_.Exception.Message,'Clarity')}finally{$tabs.UseWaitCursor=$false}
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
    $page=Page 'Shortcuts' 'Make a desktop shortcut'
    $null=Item Label 'Pick a profile, then pick Clarity ON or Clarity OFF. Use ON for your main and OFF for your other accounts.' 22 62 640 65
    $profileList=Item ComboBox '' 22 135 645 32
    $profileList.DropDownStyle='DropDownList'
    $profileList.Name='Profiles'
    $profileList.Add_SelectedIndexChanged({if($this.Enabled -and $this.SelectedIndex -ge 0 -and $this.Tag){$this.Parent.Controls['Alias'].Text=Get-ProfileTitle $this.Tag[$this.SelectedIndex].Profile}})
    $null=Item Label 'Shortcut name' 22 183 640 26
    $aliasBox=Item TextBox '' 22 212 645 30
    $aliasBox.Name='Alias'
    $aliasBox.Add_TextChanged({Update-ShortcutPreview $this.Parent})
    $enabled=Item RadioButton 'Clarity ON  (your main)' 22 255 285 35
    $enabled.Name='EnabledMode'
    $enabled.Add_CheckedChanged({Update-ShortcutPreview $this.Parent})
    $disabled=Item RadioButton 'Clarity OFF  (your other accounts)' 324 255 325 35
    $disabled.Checked=$true
    $preview=Item Label '' 22 293 645 26
    $preview.Name='Preview'
    Update-ShortcutPreview $page
    $create=Item Button 'Make shortcut' 22 325 245 40
    $create.Add_Click({
        try{
            $page=$this.Parent
            $list=$page.Controls['Profiles']
            if(!$list.Enabled -or $list.SelectedIndex -lt 0){throw 'Pick a profile first.'}
            $entry=$list.Tag[$list.SelectedIndex]
            $aliasText=$page.Controls['Alias'].Text.Trim()
            if(!$aliasText -or $aliasText.Length -gt 70 -or $aliasText.IndexOfAny([IO.Path]::GetInvalidFileNameChars()) -ge 0){throw 'Type a shorter name, without any of these: \ / : * ? " < > |'}
            $root=Split-Path $entry.Game
            if((Resolve-Game $entry.Path $entry.Profile) -ne $entry.Game){throw 'This profile changed while Options was open. Close Options and open it again.'}
            if(!$page.Controls['EnabledMode'].Checked -and (Test-OffBlocked $root)){throw 'Your ReShade.ini sets [INSTALL] BasePath, so an OFF shortcut can''t turn Clarity off. Delete that line first.'}
            $mode=if($page.Controls['EnabledMode'].Checked){'ON'}else{'OFF'}
            if([Windows.Forms.MessageBox]::Show("Put a shortcut named Clarity $aliasText - $mode on your desktop?",'Make shortcut','YesNo','Question','Button2') -ne 'Yes'){return}
            $enabled=$page.Controls['EnabledMode'].Checked;$winMain=$enabled -and [IO.Path]::GetFileName($entry.Path) -eq 'Windower.exe'
            $dest=New-GameLink $script:desktopFolder $root $entry.Path $entry.Profile (!$enabled) $aliasText -NoReplace:(!$winMain) -WindowerMain:$winMain
            [void][Windows.Forms.MessageBox]::Show("$([IO.Path]::GetFileNameWithoutExtension($dest)) is on your desktop.",'Clarity')
        }catch{[void][Windows.Forms.MessageBox]::Show($_.Exception.Message,'Shortcuts')}
    })
    $page=Page 'NVIDIA files' 'Add your NVIDIA files'
    $null=Item Label 'Clarity needs two NVIDIA files that we are not allowed to include. Add them here, or Setup will ask for them when you install.' 22 65 645 70
    $null=Item Label 'Click the button below, then drag the two files into the window that opens. Setup checks that they are the right versions for your graphics card.' 22 144 645 65
    $null=Item Label 'Setup forgets the files when you close it. Do not move or delete them until Clarity is installed.' 22 221 640 65
    $import=Item Button 'Add NVIDIA files...' 22 306 250 40
    $import.Add_Click({
        try{
            $adapters=@(Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue|ForEach-Object Name)
            $picked=Request-RuntimeFiles ($this.FindForm()) (Get-RuntimeSpec $adapters) @('nvngx_dlss.dll','nvngx_dlssnr.dll') 'Setup uses these files until you close it.' $false
            if($picked){$script:runtimeChoices=$picked;$this.Text='Files added. Change...'}
        }catch{[void][Windows.Forms.MessageBox]::Show($_.Exception.Message,'NVIDIA files')}
    })
    $page=Page 'Restore' 'Remove Clarity or go back'
    $null=Item Label 'Setup made a backup each time you installed. Pick one to put your files back the way they were before that install. Desktop shortcuts are not removed.' 22 63 645 68
    $null=Item Label 'Close the game first. If you installed more than once, start with the newest backup.' 22 137 645 55
    $backups=Item ComboBox '' 22 202 645 32
    $backups.Name='Backups'
    $backups.DropDownStyle='DropDownList'
    $location=Item Label 'Pick a backup to see its game folder.' 22 250 645 55
    $location.Name='Location'
    $backups.Add_SelectedIndexChanged({if($this.SelectedIndex -ge 0){$this.Parent.Controls['Location'].Text=$this.Tag[$this.SelectedIndex].Root}})
    $undo=Item Button 'Restore' 22 314 220 40
    $undo.Name='Undo'
    $undo.Add_Click({
        try{
            $list=$this.Parent.Controls['Backups']
            if($list.SelectedIndex -lt 0){throw 'Pick a backup first.'}
            $choice=$list.Tag[$list.SelectedIndex]
            if([Windows.Forms.MessageBox]::Show("Put back the files from $($choice.Title)?`r`n`r`nGame folder: $($choice.Root)",'Restore','YesNo','Question','Button2') -ne 'Yes'){return}
            $result=& "$PSScriptRoot\Setup.ps1" -Action Restore -Target $choice.Root -Backup $choice.Backup
            [void][Windows.Forms.MessageBox]::Show(($result -join [Environment]::NewLine),'Restore')
            $this.FindForm().Close()
        }catch{[void][Windows.Forms.MessageBox]::Show($_.Exception.Message,'Restore')}
    })
    $tabs.Add_SelectedIndexChanged({Update-OptionsTab $this})
    # The first tab is already selected when the window opens, so no change event fills it.
    $window.Add_Shown({Update-OptionsTab $this.Controls[0]})
    $page=$window
    $done=Item Button 'Done' 553 442 160 40
    $done.DialogResult='OK'
    $window.AcceptButton=$done
    $window
}




