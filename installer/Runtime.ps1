# Offline import. Paths live only in this Setup session. Never load a DLL to identify it.
function Get-RuntimeSpec([string[]]$Adapters){
    $older=[bool]($Adapters -match 'GeForce RTX [234]0\d0')
    $modern=[bool]($Adapters -match 'GeForce RTX 50\d0|Blackwell')
    $dlss='3975567B8943C53ACCE397F2B72380092F84F162D00B0D2C7D08A1025C563983'
    $modified='8270B350CD82DE5CE89806872CDD6B6A9249B80836B91BBEB3573470744CC206'
    $original='E16BCF15E16E13F527491CDF7845B2FE6521A738D8F7C9C721866A8496E1FC8E'
    $nr=@($modified)
    if($modern -and !$older){$nr+= $original}
    $guide=if($modern -and !$older){"For your RTX 50 card, use NVIDIA's own version 310.8.0, from a game that has DLSS 5."}
        elseif($older){'For your RTX 20, 30 or 40 card, use the modified version 310.8.0 from the RenoDX Discord. NVIDIA''s own version only works on RTX 50.'}
        else{'Setup can''t tell which graphics card you have. Use the modified version 310.8.0 from the RenoDX Discord, and check that Clarity supports your card first.'}
    [pscustomobject]@{Guide=$guide;Hashes=@{'nvngx_dlss.dll'=@($dlss);'nvngx_dlssnr.dll'=$nr}}
}
function Add-RuntimeSelection($State,[string[]]$Paths){
    if(!$Paths.Count){throw 'Pick the DLL files first.'}
    $batch=@{}
    foreach($path in $Paths){
        $name=[IO.Path]::GetFileName($path)
        if(!$State.Spec.Hashes.ContainsKey($name)){throw "'$name' is not one of the files Clarity needs. If it is a ZIP, extract it first, then add only the files listed here."}
        if($batch.ContainsKey($name)){throw "You added $name twice. Add only one."}
        try{
            $stream=[IO.File]::OpenRead($path)
            try{
                $algorithm=[Security.Cryptography.SHA256]::Create()
                try{$digest=[BitConverter]::ToString($algorithm.ComputeHash($stream)).Replace('-','')}
                finally{$algorithm.Dispose()}
            }finally{$stream.Dispose()}
        }catch{
            $reason=$_.Exception.GetBaseException()
            $code=$reason.HResult -band 65535
            if($code -in 225,226){throw "Windows Security blocked $name. Look in its Protection history to see why. Leave your protection on."}
            if($code -in 32,33){throw "Another program is using $name. Close that program and try again."}
            if($code -in 2,3){throw "Setup can't find $name. Extract it to a folder on this PC and add it again."}
            if($reason -is [UnauthorizedAccessException]){throw "Windows won't let Setup read $name. Copy it to another folder, like your Desktop, and add that copy."}
            throw "Setup couldn't read $name (error $code). $($reason.Message)"
        }
        if($digest -notin $State.Spec.Hashes[$name]){throw "This $name is not the version Clarity needs for your graphics card. Check the version listed above."}
        $batch[$name]=$path
    }
    foreach($key in $batch.Keys){$State.Selected[$key]=$batch[$key]}
}
function Update-RuntimeSelection($Window,[string[]]$Paths){
    $state=$Window.Tag
    $status=$Window.Controls['Status']
    $status.ForeColor=[Drawing.Color]::DarkRed
    try{
        Add-RuntimeSelection $state $Paths
        $status.Text='These files are right. Setup copies them and leaves the originals where they are.'
        $status.ForeColor=[Drawing.Color]::DarkGreen
    }catch{$status.Text=$_.Exception.Message}
    $complete=$true
    foreach($name in $state.Names){
        $ok=$state.Selected.ContainsKey($name)
        $row=$Window.Controls[$name]
        $row.Text=if($ok){"Added         $name"}else{"Still needed  $name"}
        $row.ForeColor=if($ok){[Drawing.Color]::DarkGreen}else{[Drawing.Color]::DarkSlateGray}
        if(!$ok){$complete=$false}
    }
    $finish=$Window.Controls['Finish']
    $finish.Enabled=$complete
    $finish.BackColor=if($complete){[Drawing.Color]::FromArgb(21,65,91)}else{[Drawing.Color]::WhiteSmoke}
    $finish.ForeColor=if($complete){[Drawing.Color]::White}else{[Drawing.Color]::Black}
}
function New-RuntimeDialog($Spec,[string[]]$Names,$Target,[bool]$Installing){
    $w=New-Object Windows.Forms.Form
    $w.Text='Clarity | Add NVIDIA files'
    $w.Font=New-Object Drawing.Font('Segoe UI',10)
    $w.ClientSize=New-Object Drawing.Size(660,515)
    $w.StartPosition='CenterParent'
    $w.FormBorderStyle='FixedDialog'
    $w.MaximizeBox=$false
    $w.MinimizeBox=$false
    $w.BackColor=[Drawing.Color]::White
    $w.Tag=@{Names=$Names;Spec=$Spec;Selected=@{}}
    function Field($type,$id,$caption,$x,$y,$width,$height){
        $c=New-Object "Windows.Forms.$type"
        $c.Name=$id
        $c.Text=$caption
        $c.SetBounds($x,$y,$width,$height)
        $w.Controls.Add($c)
        $c
    }
    $title=Field Label Title 'Add your NVIDIA files' 24 16 610 35
    $title.Font=New-Object Drawing.Font('Segoe UI Semibold',15)
    $null=Field Label Target $Target 26 54 610 42
    $null=Field Label DLSS '1. nvngx_dlss.dll, version 310.9.1 (64-bit). You can get it from a DLSS game or with DLSS Swapper.' 26 99 610 40
    $null=Field Label Neural ('2. nvngx_dlssnr.dll. '+$Spec.Guide) 26 142 610 65
    $help=Field LinkLabel Help 'Where to get these files (opens your browser)' 26 207 606 28
    $help.Add_LinkClicked({Start-Process 'https://github.com/OpMoonRise2/FFXI-DLSS5-Clarity#requirements'})
    $zone=Field Label Drop 'Drag the files here' 26 244 608 64
    $zone.BackColor=[Drawing.Color]::FromArgb(228,242,249)
    $zone.TextAlign='MiddleCenter'
    $zone.BorderStyle='FixedSingle'
    $y=316
    foreach($name in $Names){$null=Field Label $name "Still needed  $name" 30 $y 595 24;$y+=25}
    $null=Field Label Status 'Setup checks that these are the right files. It does not download anything.' 26 373 610 60
    $browse=Field Button Browse 'Browse...' 26 451 153 40
    $cancel=Field Button Cancel 'Cancel' 300 451 115 40
    $cancel.DialogResult='Cancel'
    $w.CancelButton=$cancel
    $caption=if($Installing){'Install'}else{'Use these files'}
    $finish=Field Button Finish $caption 426 451 208 40
    $finish.DialogResult='OK'
    $finish.BackColor=[Drawing.Color]::WhiteSmoke
    $finish.ForeColor=[Drawing.Color]::Black
    $finish.FlatStyle='Flat'
    $finish.Enabled=$false
    foreach($control in @($w,$zone)){
        $control.AllowDrop=$true
        $control.Add_DragEnter({
            if($_.Data.GetDataPresent([Windows.Forms.DataFormats]::FileDrop)){$_.Effect=[Windows.Forms.DragDropEffects]::Copy}
        })
        $control.Add_DragDrop({
            $paths=$_.Data.GetData([Windows.Forms.DataFormats]::FileDrop)
            Update-RuntimeSelection ($this.FindForm()) $paths
        })
    }
    $browse.Add_Click({
        $pick=New-Object Windows.Forms.OpenFileDialog
        $pick.Multiselect=$true
        $pick.Filter='NVIDIA runtime files|nvngx_dlss.dll;nvngx_dlssnr.dll|DLL files|*.dll'
        $pick.RestoreDirectory=$true
        try{if($pick.ShowDialog($this.FindForm()) -eq 'OK'){Update-RuntimeSelection ($this.FindForm()) $pick.FileNames}}
        finally{$pick.Dispose()}
    })
    return $w
}
function Request-RuntimeFiles($Owner,$Spec,[string[]]$Names,$Target,[bool]$Installing){
    $window=New-RuntimeDialog $Spec $Names $Target $Installing
    $wait=$Owner.UseWaitCursor
    try{
        $Owner.UseWaitCursor=$false
        if($window.ShowDialog($Owner) -eq 'OK'){return $window.Tag.Selected}
    }finally{$Owner.UseWaitCursor=$wait;$window.Dispose()}
}
