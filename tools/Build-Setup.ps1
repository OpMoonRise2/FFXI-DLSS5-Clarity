param([Parameter(Mandatory)][string]$OutputFolder,[switch]$TestOnly,[switch]$Unsigned)
$ErrorActionPreference='Stop'
$src=Join-Path $PSScriptRoot '..\installer'
$exe=Join-Path $OutputFolder 'Clarity Setup.exe'
$flags=@()
if($TestOnly){
    if((Split-Path $OutputFolder -Leaf) -notlike '*-TEST-ONLY'){throw 'Local build requires a test directory.'}
    $flags+= '/define:LOCAL_TEST'
}elseif($Unsigned){
    # Unsigned public build: the scripts carry no signature, so Setup cannot require AllSigned.
    $flags+= '/define:UNSIGNED_RELEASE'
}
& "$env:SystemRoot\Microsoft.NET\Framework64\v4.0.30319\csc.exe" @flags /nologo /target:winexe /optimize+ "/win32icon:$src\Artwork\Clarity.ico" "/out:$exe" "$src\Clarity.cs"
if($LASTEXITCODE){throw 'Clarity Setup compilation failed'}
Copy-Item -LiteralPath $exe -Destination "$OutputFolder\payload\FFXI-Clarity-multibox\ClarityOff.exe"
Copy-Item -LiteralPath "$src\ClaritySetup.ps1" -Destination $OutputFolder
Copy-Item -LiteralPath "$src\Detection.ps1" -Destination $OutputFolder
Copy-Item -LiteralPath "$src\Options.ps1" -Destination $OutputFolder
Copy-Item -LiteralPath "$src\Shortcuts.ps1" -Destination $OutputFolder
Copy-Item -LiteralPath "$src\Artwork" -Destination $OutputFolder -Recurse -Force
Copy-Item -LiteralPath "$src\Runtime.ps1" -Destination $OutputFolder

