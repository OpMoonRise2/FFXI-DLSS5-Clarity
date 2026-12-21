param([Parameter(Mandatory)][string]$Archive,[Parameter(Mandatory)][string]$Folder)
$ErrorActionPreference='Stop'
$mp=Get-MpComputerStatus
if(!$mp.AntivirusEnabled -or !$mp.RealTimeProtectionEnabled -or $mp.DefenderSignaturesOutOfDate){throw 'Require active, current Microsoft Defender.'}
$scanner="$env:ProgramData\Microsoft\Windows Defender\Platform\CurrentVersion\MpCmdRun.exe"
if(!(Test-Path -LiteralPath $scanner)){throw 'Microsoft Defender scanner unavailable.'}
$start=Get-Date
$initial=(Get-FileHash -LiteralPath $Archive).Hash
foreach($target in $Folder,$Archive){
    & $scanner -Scan -ScanType 3 -File $target -DisableRemediation
    if($LASTEXITCODE -ne 0){throw "Defender scan did not pass: $target"}
}
$events=Get-WinEvent -LogName 'Microsoft-Windows-Windows Defender/Operational' -MaxEvents 1000
if($events | Where-Object {$_.TimeCreated -ge $start -and $_.Id -in 1116,1117,1006,1007,1008,1002,1005}){throw 'Defender reported a detection or incomplete scan. Review protection history.'}
if((Get-FileHash -LiteralPath $Archive).Hash -ne $initial){throw 'Archive changed during verification.'}
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip=[IO.Compression.ZipFile]::OpenRead($Archive)
try {
    $manifest=Get-Content "$Folder\manifest.json" -Raw|ConvertFrom-Json
    $expected=@{'manifest.json'=(Get-FileHash "$Folder\manifest.json").Hash}
    foreach($p in $manifest.Files.PSObject.Properties){$expected.Add($p.Name,$p.Value)}
    $prefix=(Split-Path $Folder -Leaf)+'\'
    foreach($entry in $zip.Entries){
        $path=$entry.FullName.Replace('/','\')
        if(!$path.StartsWith($prefix,[StringComparison]::Ordinal) -or $path -match '(^|\\)\.\.?(\\|$)|:'){throw "Invalid ZIP entry: $path"}
        if(!$entry.Name){continue}
        $name=$path.Substring($prefix.Length)
        if(!$expected.ContainsKey($name) -or $name -eq 'payload\windower\dxgi.dll'){throw "Unexpected ZIP entry: $name"}
        $stream=$entry.Open()
        $sha=[Security.Cryptography.SHA256]::Create()
        try{$hash=[BitConverter]::ToString($sha.ComputeHash($stream)).Replace('-','')}finally{$sha.Dispose();$stream.Dispose()}
        if($hash -ne $expected[$name] -or $hash -ne (Get-FileHash -LiteralPath (Join-Path $Folder $name)).Hash){throw "Content mismatch: $name"}
        $expected.Remove($name)
    }
    if($expected.Count){throw 'Files missing from archive.'}
} finally {$zip.Dispose()}
"Local checks passed for $initial, Defender $($mp.AntivirusSignatureVersion). Clean Windows download and launch tests remain required."
