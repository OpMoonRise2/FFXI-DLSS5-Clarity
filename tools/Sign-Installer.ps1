param([Parameter(Mandatory)][string]$Folder,[Parameter(Mandatory)][string]$Metadata,
      [Parameter(Mandatory)][string]$Library,[Parameter(Mandatory)][string]$Publisher)
$ErrorActionPreference='Stop'
if($Folder -like '*-TEST-ONLY' -or (Test-Path "$Folder\manifest.json")){throw 'Refusing test or previously packaged folder.'}
$kits=Join-Path ([Environment]::GetFolderPath('ProgramFilesX86')) 'Windows Kits\10\bin'
$tool=Get-ChildItem "$kits\*\x64\signtool.exe" | Sort-Object {[version]$_.Directory.Parent.Name} -Descending | Select-Object -First 1 -ExpandProperty FullName
if(!$tool){throw 'Install the x64 Windows SDK.'}
foreach($path in $tool,$Library){
    $sig=Get-AuthenticodeSignature -LiteralPath $path
    if($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch '(^|, )O=Microsoft Corporation(,|$)'){throw "Untrusted signing tool: $path"}
}
$profile=Get-Content -Raw -LiteralPath $Metadata|ConvertFrom-Json
if($profile.Endpoint -notmatch '^https://[a-z0-9-]+\.codesigning\.azure\.net/?$' -or !$profile.CodeSigningAccountName -or !$profile.CertificateProfileName){throw 'Invalid Artifact Signing metadata.'}
# Only first-party installer files. Do not sign bundled third-party binaries.
foreach($name in 'Clarity Setup.exe','ClaritySetup.ps1','Detection.ps1','Options.ps1','Runtime.ps1','Setup.ps1','CollectLogs.ps1'){
    $file=Join-Path $Folder $name
    if((Get-Item -LiteralPath $file).Attributes -band [IO.FileAttributes]::ReparsePoint){throw "Linked input: $name"}
    & $tool sign /fd SHA256 /tr http://timestamp.acs.microsoft.com /td SHA256 /dlib $Library /dmdf $Metadata $file
    if($LASTEXITCODE -ne 0){throw "Signing failed: $name"}
    & $tool verify /pa /tw $file
    if($LASTEXITCODE -ne 0){throw "Windows verification failed: $name"}
    $sig=Get-AuthenticodeSignature -LiteralPath $file
    if($sig.Status -ne 'Valid' -or !$sig.TimeStamperCertificate -or $sig.SignerCertificate.Subject -ne $Publisher){
        throw "Expected a timestamped signature from the configured publisher: $name"
    }
}
$off="$Folder\payload\FFXI-Clarity-multibox\ClarityOff.exe"
Copy-Item -LiteralPath "$Folder\Clarity Setup.exe" -Destination $off -Force
if((Get-FileHash -LiteralPath $off).Hash -ne (Get-FileHash -LiteralPath "$Folder\Clarity Setup.exe").Hash){throw 'Off launcher mismatch.'}
