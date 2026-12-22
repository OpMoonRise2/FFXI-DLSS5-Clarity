# Discovery of VanaCore installs without the UI: the CatsEyeXI launcher's layout (VanaCore.exe --ini vanacore.<id>.ini,
# no bootloader: the game runs in a second VanaCore.exe) next to a start script with a bootloader. Run from the repo root on Windows.
param([string]$Installer=(Join-Path $PSScriptRoot '..\installer'))
$ErrorActionPreference='Stop'
. (Join-Path $Installer 'Detection.ps1')
$base=Join-Path ([IO.Path]::GetTempPath()) ('ClarityVanaCore-'+[guid]::NewGuid())
function Require($condition,$text){if(!$condition){throw "FAIL: $text"};"PASS: $text"}
try {
    $c="$base\catseyexi-client"
    $v="$c\Vanacore"
    $pol="$c\Game\PlayOnlineViewer"
    $null=New-Item "$c\Ashita\bootloader",$pol,"$v\dlss" -ItemType Directory -Force
    foreach($file in "$c\Ashita\bootloader\pol.exe","$pol\pol.exe","$v\VanaCore.exe","$v\VanaCoreApp.exe","$v\xiloader-3.0.0.exe"){[IO.File]::WriteAllText($file,'')}
    @('; comments only','[client]',"pol=$pol",'[graphics]','renderer=d3d12')|Set-Content "$v\vanacore.ini"
    @('[client]',';bootloader=pol.exe','[graphics]',';renderer=d3d12')|Set-Content "$v\vanacore.example.ini"
    # The CatsEyeXI launcher's profile: its own login, renderer=d3d12.
    @('[client]',"pol=$pol",'defaults=10','[graphics]','renderer=d3d12','[ffxi]','mode=borderless fullscreen')|Set-Content "$v\vanacore.533a084b8750.ini"
    # A profile on the game's own Direct3D 8.
    @('[client]','pol=..\Game\PlayOnlineViewer','[graphics]','renderer=d3d8')|Set-Content "$v\vanacore.d3d8test.ini"
    # A local server through a start script and a bootloader.
    @('[client]','bootloader=xiloader-3.0.0.exe',"pol=$pol",'[server]','server=127.0.0.1','[graphics]','renderer=d3d12')|Set-Content "$v\vanacore.lsb.ini"
    '@start "" VanaCore.exe --ini vanacore.lsb.ini --server 127.0.0.1'|Set-Content "$v\VanaCore-LSB.bat" -Encoding ASCII

    $items=@(Get-ClientCatalog -Roots @($base)|Where-Object Kind -eq 'VanaCore')
    $items|ForEach-Object {"  found: $($_.Name) | $($_.Profile) | $($_.Game) | $($_.Renderer)"}
    Require ($items.Count -eq 3) 'Two launcher profiles and one start script; example and duplicate lsb ini left out'
    $cats=@($items|Where-Object Profile -eq 'vanacore.533a084b8750.ini')
    Require ($cats.Count -eq 1 -and $cats[0].Game -eq "$v\VanaCore.exe") 'CatsEyeXI launcher profile found; the game runs in VanaCore.exe, so Clarity goes in the Vanacore folder'
    Require ($cats[0].Renderer -eq 'd3d12' -and $cats[0].Name -eq 'catseyexi-client / 533a084b8750') 'Its renderer and name'
    $d8=@($items|Where-Object Profile -eq 'vanacore.d3d8test.ini')
    Require ($d8.Count -eq 1 -and $d8[0].Game -eq "$v\VanaCore.exe" -and $d8[0].Renderer -eq 'd3d8') 'd3d8 profile found and its renderer read'
    $lsb=@($items|Where-Object Path -like '*.bat')
    Require ($lsb.Count -eq 1 -and $lsb[0].Game -eq "$v\xiloader-3.0.0.exe" -and $lsb[0].Renderer -eq 'd3d12') 'Start script keeps its bootloader and reads the renderer of the ini it passes'
    Require ((Get-VanaCoreRenderer "$v\VanaCore.exe" 'vanacore.none.ini') -eq 'd3d8') 'A profile without renderer is on VanaCore default d3d8: vanacore.ini is not read with --ini'
    Remove-Item "$v\vanacore.ini"
    Require ((Get-VanaCoreRenderer "$v\VanaCore.exe" 'vanacore.none.ini') -eq 'd3d8') 'No renderer anywhere means VanaCore default d3d8'
    # Game not found? on the client root or on the Vanacore folder itself finds the same profiles.
    Require (@(Get-ClientCatalog -Roots @($c)|Where-Object Kind -eq 'VanaCore').Count -eq 3) 'Game not found? on catseyexi-client'
    Require (@(Get-ClientCatalog -Roots @($v)|Where-Object Kind -eq 'VanaCore').Count -eq 3) 'Game not found? on Vanacore'
}finally{
    if((Test-Path -LiteralPath $base) -and (Split-Path $base -Leaf) -match '^ClarityVanaCore-[0-9a-f-]{36}$'){Remove-Item -LiteralPath $base -Recurse -Force}
}
