<#
.SYNOPSIS
  Finishes a release folder whose first-party files were signed: checks every signature, puts the signed launcher
  in the multibox folder, writes manifest.json, makes the ZIP and (unless -SkipDefenderScan) scans it with Defender.
  Third-party binaries are never signed here: they ship as their authors released them.
#>
param(
    [Parameter(Mandatory)][string]$Folder,
    [Parameter(Mandatory)][string]$Version,
    [string]$ForkCommit = '',
    # Regex for the signer certificate subject, e.g. '^CN=SignPath Foundation,'
    [string]$PublisherPattern,
    # Unsigned public build: skip the signature checks (everything else, including the Defender scan, still runs).
    [switch]$Unsigned,
    [switch]$SkipDefenderScan
)
$ErrorActionPreference = 'Stop'
$Folder = (Resolve-Path -LiteralPath $Folder).Path.TrimEnd('\')
if($Folder -like '*-TEST-ONLY' -or (Test-Path -LiteralPath "$Folder\manifest.json")){throw 'Refusing test or previously packaged folder.'}
if((Split-Path $Folder -Leaf) -ne "FFXI-DLSS5-Clarity-$Version"){throw "Folder name must be FFXI-DLSS5-Clarity-$Version."}
function Hash($p) { (Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash }

if(!$Unsigned -and !$PublisherPattern){throw 'PublisherPattern is required for a signed build.'}
# Same list as Sign-Installer.ps1 and .signpath/artifact-configuration.xml.
if(!$Unsigned){foreach($name in 'Clarity Setup.exe','ClaritySetup.ps1','Detection.ps1','Options.ps1','Runtime.ps1','Shortcuts.ps1','Setup.ps1','CollectLogs.ps1'){
    $file = Join-Path $Folder $name
    if(!(Test-Path -LiteralPath $file)){throw "Missing first-party file: $name"}
    $sig = Get-AuthenticodeSignature -LiteralPath $file
    if($sig.Status -ne 'Valid'){throw "Not validly signed ($($sig.Status)): $name"}
    if(!$sig.TimeStamperCertificate){throw "Signature has no timestamp: $name"}
    if($sig.SignerCertificate.Subject -notmatch $PublisherPattern){throw "Unexpected signer '$($sig.SignerCertificate.Subject)': $name"}
}}
$off = "$Folder\payload\FFXI-Clarity-multibox\ClarityOff.exe"
Copy-Item -LiteralPath "$Folder\Clarity Setup.exe" -Destination $off -Force
if((Hash $off) -ne (Hash "$Folder\Clarity Setup.exe")){throw 'Off launcher mismatch.'}

$hashes = @{}
Get-ChildItem -LiteralPath $Folder -Recurse -File | ForEach-Object { $hashes[$_.FullName.Substring($Folder.Length + 1)] = Hash $_.FullName }
@{ Version = $Version; ForkCommit = $ForkCommit; Files = $hashes } | ConvertTo-Json -Depth 4 |
  Set-Content -LiteralPath (Join-Path $Folder 'manifest.json') -Encoding UTF8

Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = "$Folder.zip"; if(Test-Path -LiteralPath $zip){throw "Archive already exists: $zip"}
$candidate = "$Folder.pending.zip"
if(Test-Path -LiteralPath $candidate){throw 'Pending archive already exists.'}
[IO.Compression.ZipFile]::CreateFromDirectory($Folder, $candidate, [IO.Compression.CompressionLevel]::Optimal, $true)
if($SkipDefenderScan){
    Write-Warning 'Defender scan skipped. Run tools\Test-ReleaseProtection.ps1 on this ZIP on a PC with Defender on before publishing.'
}else{
    & "$PSScriptRoot\Test-ReleaseProtection.ps1" -Archive $candidate -Folder $Folder
}
Move-Item -LiteralPath $candidate -Destination $zip
"Built $zip  ($([math]::Round((Get-Item -LiteralPath $zip).Length / 1MB)) MB)  SHA256 $(Hash $zip)"
