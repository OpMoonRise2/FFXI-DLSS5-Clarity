param([Parameter(Mandatory)][string]$Package,[ValidateSet("4080","5080")]$Gpu="4080")
$ErrorActionPreference='Stop'
. "$Package\ClaritySetup.ps1" -TestOnly
$root=Join-Path $env:TEMP ('ClarityFresh-'+[guid]::NewGuid())
$branch=if($Gpu -eq "4080"){"RTX20-40"}else{"RTX50"}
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
    Run-Setup Install -Quick
    if($summary.Text -ne 'Clarity installed'){throw $log.Text}
    if(Compare-Object $before @(DesktopLinks)){throw 'Desktop changed'}
    foreach($n in 'nvngx_dlss.dll','nvngx_dlssnr.dll'){
        if((Get-FileHash "$root\bootloader\host64\$n").Hash -ne (Get-FileHash "$root\Clarity\Runtime\$branch\$n").Hash){throw $n}
    }
    "PASS $Gpu isolated GUI install, both verified runtimes, no desktop changes"
}finally{
    $env:LOCALAPPDATA=$oldData
    $form.Dispose()
    if((Test-Path -LiteralPath $root) -and (Resolve-Path -LiteralPath $root).Path -eq $root -and (Split-Path $root -Leaf) -match '^ClarityFresh-[a-f0-9-]{36}$'){Remove-Item -LiteralPath $root -Recurse -Force}
}

