# Offline import. Paths live only in this Setup session. Never load a DLL to identify it.
function Get-RuntimeSpec([string[]]$Adapters){
    $older=[bool]($Adapters -match 'GeForce RTX [234]0\d0')
    $modern=[bool]($Adapters -match 'GeForce RTX 50\d0|Blackwell')
    $dlss='3975567B8943C53ACCE397F2B72380092F84F162D00B0D2C7D08A1025C563983'
    $modified='8270B350CD82DE5CE89806872CDD6B6A9249B80836B91BBEB3573470744CC206'
    $original='E16BCF15E16E13F527491CDF7845B2FE6521A738D8F7C9C721866A8496E1FC8E'
    $nr=@($modified)
    if($modern -and !$older){$nr+= $original}
    $guide=if($modern -and !$older){"RTX 50: use NVIDIA's original signed 310.8.0 neural DLL from a compatible game."}
        elseif($older){'RTX 20 / 30 / 40: use the modified 310.8.0 neural DLL described in the RenoDX guide. The original is for RTX 50 only.'}
        else{'GPU generation unclear. Only the tested modified 310.8.0 neural DLL is accepted. Check the GPU requirements before continuing.'}
    [pscustomobject]@{Guide=$guide;Hashes=@{'nvngx_dlss.dll'=@($dlss);'nvngx_dlssnr.dll'=$nr}}
}
function Add-RuntimeSelection($State,[string[]]$Paths){
    if(!$Paths.Count){throw 'Choose the extracted DLL files.'}
    $batch=@{}
    foreach($path in $Paths){
        $name=[IO.Path]::GetFileName($path)
        if(!$State.Spec.Hashes.ContainsKey($name)){throw "Unexpected file '$name'. Extract the archive first and choose only the two DLL names shown."}
        if($batch.ContainsKey($name)){throw "Select only one copy of $name."}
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
            if($code -in 225,226){throw "Windows security blocked $name. Check Protection history and leave protection enabled."}
            if($code -in 32,33){throw "$name is in use. Close any program writing to it and try again."}
            if($code -in 2,3){throw "$name was not found. Extract it to a local folder and select it again."}
            if($reason -is [UnauthorizedAccessException]){throw "Access denied reading $name. Choose a readable local copy."}
            throw "Cannot verify $name (error $code). $($reason.Message)"
        }
        if($digest -notin $State.Spec.Hashes[$name]){throw "$name does not match a tested build for this GPU. Check the source and version above."}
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
        $status.Text='File checks passed. Your original files stay where they are.'
        $status.ForeColor=[Drawing.Color]::DarkGreen
    }catch{$status.Text=$_.Exception.Message}
    $complete=$true
    foreach($name in $state.Names){
        $ok=$state.Selected.ContainsKey($name)
        $row=$Window.Controls[$name]
        $row.Text=if($ok){"Verified     $name"}else{"Waiting      $name"}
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
    $title=Field Label Title 'Add the required NVIDIA files' 24 16 610 35
    $title.Font=New-Object Drawing.Font('Segoe UI Semibold',15)
    $null=Field Label Target $Target 26 54 610 42
    $null=Field Label DLSS '1. Find nvngx_dlss.dll (310.9.1, x64) in a DLSS game or DLSS Swapper.' 26 99 610 40
    $null=Field Label Neural ('2. Find nvngx_dlssnr.dll. '+$Spec.Guide) 26 142 610 65
    $help=Field LinkLabel Help 'Open the file requirements and source links in your browser' 26 207 606 28
    $help.Add_LinkClicked({Start-Process 'https://github.com/OpMoonRise2/FFXI-DLSS5-Clarity#requirements'})
    $zone=Field Label Drop 'Drop extracted DLLs here, together or one at a time' 26 244 608 64
    $zone.BackColor=[Drawing.Color]::FromArgb(228,242,249)
    $zone.TextAlign='MiddleCenter'
    $zone.BorderStyle='FixedSingle'
    $y=316
    foreach($name in $Names){$null=Field Label $name "Waiting      $name" 30 $y 595 24;$y+=25}
    $null=Field Label Status 'Setup checks SHA-256 locally. It does not download any DLLs.' 26 373 610 60
    $browse=Field Button Browse 'Browse files...' 26 451 153 40
    $cancel=Field Button Cancel 'Cancel' 300 451 115 40
    $cancel.DialogResult='Cancel'
    $w.CancelButton=$cancel
    $caption=if($Installing){'Finish installation'}else{'Use selected files'}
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
