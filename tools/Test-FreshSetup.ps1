param([Parameter(Mandatory)][string]$Package,[Parameter(Mandatory)][string]$NvidiaDir,[ValidateSet("4080","5080")]$Gpu="4080")
$ErrorActionPreference='Stop'
. "$Package\ClaritySetup.ps1" -TestOnly
$root=Join-Path $env:TEMP ('ClarityFresh-'+[guid]::NewGuid())
$files=@('nvngx_dlss.dll','nvngx_dlssnr.dll')
$paths=@($files|ForEach-Object {(Resolve-Path -LiteralPath (Join-Path $NvidiaDir $_)).Path})
$script:mode='cancel'
$script:requests=0
function Assert-Import($condition,$label){if(!$condition){throw "FAIL $label"};"PASS $label"}
function Send-TestDrop($dialog,[string[]]$items){
    $data=New-Object Windows.Forms.DataObject
    $data.SetData([Windows.Forms.DataFormats]::FileDrop,$items)
    $event=[Windows.Forms.DragEventArgs]::new($data,0,0,0,[Windows.Forms.DragDropEffects]::Copy,[Windows.Forms.DragDropEffects]::None)
    $zone=$dialog.Controls['Drop']
    foreach($method in 'OnDragEnter','OnDragDrop'){
        $null=[Windows.Forms.Control].GetMethod($method,[Reflection.BindingFlags]'Instance,NonPublic').Invoke($zone,@($event))
    }
    if($event.Effect -ne 'Copy'){throw 'Drop not accepted'}
}
function Request-RuntimeFiles($Owner,$Spec,[string[]]$Names,$Target,[bool]$Installing){
    $script:requests++
    $window=New-RuntimeDialog $Spec $Names $Target $Installing
    try{
        $window.Show()
        $window.Hide()
        if($window.Controls['Finish'].Enabled){throw 'Premature finish'}
        if($script:mode -eq 'cancel'){return}
        if($script:mode -eq 'single'){
            if($Names.Count -ne 1 -or $Names[0] -ne 'nvngx_dlssnr.dll'){throw 'Expected only neural DLL'}
            Send-TestDrop $window @($paths[1])
        }else{
            if($Names.Count -ne 2){throw "Expected two DLLs, got $Names"}
            Send-TestDrop $window @("$script:root\wrong.zip")
            if($window.Controls['Status'].Text -notmatch 'not one of the files Clarity needs'){throw 'Wrong type accepted'}
            Send-TestDrop $window @($paths[0],"$script:root\nvngx_dlssnr.dll")
            if($window.Tag.Selected.Count -or $window.Controls['Status'].Text -notmatch 'does not match'){throw "Unexpected rejection state: $($window.Controls['Status'].Text)"}
            Send-TestDrop $window @($paths[0])
            if($window.Controls['Finish'].Enabled -or $window.Tag.Selected.Count -ne 1){throw 'Incomplete selection'}
            Send-TestDrop $window @($paths[1])
        }
        if(!$window.Controls['Finish'].Enabled){throw $window.Controls['Status'].Text}
        return $window.Tag.Selected
    }finally{$window.Dispose()}
}
$oldData=$env:LOCALAPPDATA
function Get-Process {param($Name,$ErrorAction) @()}
function Get-CimInstance {param($ClassName,$ErrorAction) [pscustomobject]@{Name="NVIDIA GeForce RTX $Gpu"}}
function New-GameLink {throw 'Automatic shortcut creation attempted'}
function DesktopLinks {Get-ChildItem -LiteralPath ([Environment]::GetFolderPath('DesktopDirectory')) -Filter '*.lnk'|ForEach-Object { $_.Name+(Get-FileHash -LiteralPath $_.FullName).Hash }}
try{
    $before=@(DesktopLinks)
    $env:LOCALAPPDATA=$root
    $null=New-Item -ItemType Directory -Path "$root\config\boot","$root\bootloader"
    [IO.File]::WriteAllText("$root\Ashita-cli.exe",'')
    [IO.File]::WriteAllText("$root\bootloader\xiloader.exe",'')
    @('[ashita.boot]','file = .\bootloader\xiloader.exe')|Set-Content "$root\config\boot\Test.ini"
    $script:catalog=@(Get-ClientCatalog -Roots @($root))
    Select-Client "$root\Ashita-cli.exe" 'Test.ini'
    if($game.Text -ne "$root\bootloader\xiloader.exe"){throw 'Wrong target'}
    [IO.File]::WriteAllText("$script:root\nvngx_dlssnr.dll",'invalid')
    $spec=Get-RuntimeSpec @("NVIDIA GeForce RTX $Gpu")
    $dialog=New-RuntimeDialog $spec $files 'Fixture' $false
    try{
        Send-TestDrop $dialog $paths
        Assert-Import ($dialog.Controls['Finish'].Enabled -and $dialog.Tag.Selected.Count -eq 2) 'both DLLs accepted in one drop'
    }finally{$dialog.Dispose()}
    $older=Get-RuntimeSpec @('NVIDIA GeForce RTX 4070 Ti SUPER')
    $newer=Get-RuntimeSpec @('NVIDIA GeForce RTX 5080')
    Assert-Import ($older.Hashes[$files[1]].Count -eq 1 -and $newer.Hashes[$files[1]].Count -eq 2) 'RTX-specific allowlists'
    Run-Setup Install -Quick
    if($summary.Text -ne 'Install canceled'){throw "$($summary.Text) $($log.Text)"}
    Assert-Import (@(Get-ChildItem "$root\bootloader" -Force).Count -eq 1) 'cancel made no writes'
    $script:mode='full'
    Run-Setup Install -Quick
    if($summary.Text -ne 'Clarity is installed'){throw $log.Text}
    Assert-Import ($script:requests -eq 2) 'invalid batch rejected and separate drops completed'
    foreach($n in $files){
        Assert-Import ((Get-FileHash "$root\bootloader\host64\$n").Hash -eq (Get-FileHash "$NvidiaDir\$n").Hash) "$n verified after copy"
    }
    $script:mode='single'
    [IO.File]::WriteAllText("$root\bootloader\host64\nvngx_dlssnr.dll",'unrecognized')
    Run-Setup Install -Quick
    Assert-Import ($script:requests -eq 3 -and $summary.Text -eq 'Clarity is installed') 'requested only unrecognized DLL'
    Run-Setup Install -Quick
    Assert-Import ($script:requests -eq 3 -and $summary.Text -eq 'Clarity is installed') 'verified installation needs no further drop'
    Assert-Import (!(Compare-Object $before @(DesktopLinks))) 'desktop unchanged'
}finally{
    $env:LOCALAPPDATA=$oldData
    $form.Dispose()
    if((Test-Path -LiteralPath $root) -and (Resolve-Path -LiteralPath $root).Path -eq $root -and (Split-Path $root -Leaf) -match '^ClarityFresh-[a-f0-9-]{36}$'){Remove-Item -LiteralPath $root -Recurse -Force}
}

