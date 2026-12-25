[CmdletBinding()]
param([ValidateSet('Check','Install','Restore')][string]$Action='Check', [string]$Target, [string]$Backup, [ValidateRange(0,8192)][int]$DepthFilter=4096, [switch]$SkipGpuCheck, [switch]$AllowDlaaOnly, [string]$Windower, [ValidateRange(1.1,4.0)][double]$SuperSampling=1.6, [string[]]$OffProfile, [string]$VanaCoreIni, [string]$Ashita, [string[]]$OffProgram)
$ErrorActionPreference='Stop'
$targetGiven = ![string]::IsNullOrWhiteSpace($Target)
if ([string]::IsNullOrWhiteSpace($Target)) { $Target = [IO.Directory]::GetParent([IO.Directory]::GetParent($PSScriptRoot).FullName).FullName }
# Paths as people paste them: quotes around them, a space or a backslash at the end.
function CleanPath([string]$s) { $s = $s.Trim().Trim('"').Trim(); if ($s.Length -gt 3) { $s = $s.TrimEnd('\') }; $s }
$Target = CleanPath $Target
if ($Backup) { $Backup = CleanPath $Backup }
# Restore.cmd gives no -Target: a backup folder sits inside the folder it was made for, wherever the package is.
if ($Action -eq 'Restore' -and !$targetGiven -and $Backup -and (Test-Path -LiteralPath (Join-Path $Backup 'receipt.json'))) { $Target = Split-Path ((Resolve-Path -LiteralPath $Backup).Path) -Parent }
function Hash([string]$p) {
    try {
        $stream=[IO.File]::OpenRead($p)
        try {
            $sha=[Security.Cryptography.SHA256]::Create()
            try { return [BitConverter]::ToString($sha.ComputeHash($stream)).Replace('-','') }
            finally { $sha.Dispose() }
        } finally { $stream.Dispose() }
    } catch {
        $code=$_.Exception.GetBaseException().HResult -band 65535
        if($code -in 225,226){
            throw "Windows security blocked or removed '$p'. Stop installation and review Windows Security > Protection history. Leave protection enabled and do not restore the file."
        }
        if($code -in 2,3){throw "Missing file '$p'. Check Protection history before downloading a replacement from the official release page."}
        throw
    }
}
function WriteText($p,$s) { [void][IO.Directory]::CreateDirectory((Split-Path $p -Parent)); [IO.File]::WriteAllText($p,$s,[Text.UTF8Encoding]::new($false)) }
# Puts a file in place so that an interruption leaves either the old file or the new one, never half of one.
function PutBytes([string]$p, [byte[]]$bytes) {
    [void][IO.Directory]::CreateDirectory((Split-Path $p -Parent)); $tmp = "$p.clarity-tmp"; [IO.File]::WriteAllBytes($tmp, $bytes)
    if (Test-Path -LiteralPath $p -PathType Leaf) {
        try { [IO.File]::Replace($tmp, $p, $null) } catch { Copy-Item -LiteralPath $tmp -Destination $p -Force; Remove-Item -LiteralPath $tmp -Force }
    } else { Move-Item -LiteralPath $tmp -Destination $p }
}
function PutFile([string]$src, [string]$p) { PutBytes $p ([IO.File]::ReadAllBytes($src)) }
# A VanaCore profile belongs to its launcher and can be in any encoding (UTF-8, UTF-16, Shift-JIS, ANSI). Only ASCII is
# ever added to it, so it is read in a way that gives every byte back unchanged: UTF-16 by its byte-order mark (or,
# without one, by the zero bytes of its first characters), everything else one byte per character.
function ReadIniBytes([string]$p) {
    $b = [IO.File]::ReadAllBytes($p); $skip = 0; $enc = [Text.Encoding]::GetEncoding(28591)
    if ($b.Length -ge 2 -and $b[0] -eq 0xFF -and $b[1] -eq 0xFE) { $enc = [Text.Encoding]::Unicode; $skip = 2 }
    elseif ($b.Length -ge 2 -and $b[0] -eq 0xFE -and $b[1] -eq 0xFF) { $enc = [Text.Encoding]::BigEndianUnicode; $skip = 2 }
    elseif ($b.Length -ge 3 -and $b[0] -eq 0xEF -and $b[1] -eq 0xBB -and $b[2] -eq 0xBF) { $skip = 3 }
    elseif ($b.Length -ge 4 -and $b[0] -ne 0 -and $b[1] -eq 0 -and $b[2] -ne 0 -and $b[3] -eq 0) { $enc = [Text.Encoding]::Unicode }
    elseif ($b.Length -ge 4 -and $b[0] -eq 0 -and $b[1] -ne 0 -and $b[2] -eq 0 -and $b[3] -ne 0) { $enc = [Text.Encoding]::BigEndianUnicode }
    $len = $b.Length - $skip; $odd = 0; if ($enc.GetByteCount('a') -eq 2 -and ($len % 2)) { $odd = 1 }   # a stray last byte is carried as it is
    $head = [byte[]]::new($skip); [Array]::Copy($b, $head, $skip)
    $tail = [byte[]]::new($odd); if ($odd) { $tail[0] = $b[$b.Length - 1] }
    @{ Text = $enc.GetString($b, $skip, $len - $odd); Enc = $enc; Head = $head; Tail = $tail }
}
function WriteIniBytes([string]$p, $f, [string]$text) {
    $body = $f.Enc.GetBytes($text); $all = [byte[]]::new($f.Head.Length + $body.Length + $f.Tail.Length)
    [Array]::Copy($f.Head, $all, $f.Head.Length); [Array]::Copy($body, 0, $all, $f.Head.Length, $body.Length)
    [Array]::Copy($f.Tail, 0, $all, $f.Head.Length + $body.Length, $f.Tail.Length)
    PutBytes $p $all
}
# The lines of an ini text, each with its own line end, and where [graphics] and its d3d8.ignore line are.
# -Zero: only a d3d8.ignore line that reads 0 counts (the one Install wrote).
function FindVanaIgnore([string]$t, [switch]$Zero) {
    $lines = [Collections.Generic.List[string]]::new(); $lines.AddRange([string[]][regex]::Split($t, '(?<=\n)'))
    $in = $false; $head = -1; $key = -1
    for ($k = 0; $k -lt $lines.Count; $k++) {
        $c = $lines[$k].TrimEnd("`r", "`n")
        if ($c -match '^\s*\[([^\]]+)\]') { $in = $Matches[1].Trim() -eq 'graphics'; if ($in -and $head -lt 0) { $head = $k }; continue }
        if ($in -and $key -lt 0 -and $c -match $(if ($Zero) { '^\s*d3d8\.ignore\s*=\s*0\s*$' } else { '^\s*d3d8\.ignore\s*=' })) { $key = $k; $head = $k; while ($lines[$head].TrimEnd("`r", "`n") -notmatch '^\s*\[') { $head-- } }
    }
    @{ Lines = $lines; Head = $head; Key = $key }
}
# Makes [graphics] d3d8.ignore read 0 and says how, so Restore can put back exactly what was there:
# 'value' (a line that said something else; Was holds it), 'line' (added under the existing section),
# 'section' (section and line added at the end), 'file' (there was no profile file).
function Set-VanaIgnore([string]$p) {
    if (!(Test-Path -LiteralPath $p)) { [IO.File]::WriteAllBytes($p, [Text.Encoding]::ASCII.GetBytes("[graphics]`r`nd3d8.ignore=0`r`n")); return @{ Mode = 'file' } }
    $f = ReadIniBytes $p; $t = $f.Text
    $nl = $(if ($t.Contains("`r`n")) { "`r`n" } elseif ($t.Contains("`n")) { "`n" } else { "`r`n" })
    $at = FindVanaIgnore $t; $lines = $at.Lines; $key = $at.Key; $head = $at.Head
    if ($key -ge 0) {
        $c = $lines[$key].TrimEnd("`r", "`n"); $end = $lines[$key].Substring($c.Length)
        $lines[$key] = 'd3d8.ignore=0' + $end; $rec = @{ Mode = 'value'; Was = $c }
    } elseif ($head -ge 0) {
        $c = $lines[$head].TrimEnd("`r", "`n"); $end = $lines[$head].Substring($c.Length)
        if ($end) { $lines.Insert($head + 1, 'd3d8.ignore=0' + $end) } else { $lines[$head] = $c + $nl; $lines.Insert($head + 1, 'd3d8.ignore=0') }
        $rec = @{ Mode = 'line' }
    } else {
        $t2 = [string]::Concat($lines); if ($t2 -and !$t2.EndsWith("`n")) { $t2 += $nl }
        WriteIniBytes $p $f ($t2 + '[graphics]' + $nl + 'd3d8.ignore=0' + $nl); return @{ Mode = 'section' }
    }
    WriteIniBytes $p $f ([string]::Concat($lines)); $rec
}
# Takes back what Set-VanaIgnore did. A profile nobody touched since Install gets its saved copy back, byte for byte.
# One the launcher rewrote keeps its text: only the d3d8.ignore=0 line under [graphics] is taken out (or given its
# earlier value back). Returns $true when something was changed.
function Undo-VanaIgnore([string]$p, $rec, [string]$saved) {
    $mode = "$($rec.Mode)"; $was = "$($rec.Was)"; $after = "$($rec.After)"; $hasCopy = Test-Path -LiteralPath $saved -PathType Leaf
    if ($after -and (Hash $p) -eq $after) {
        if ($hasCopy) { PutFile $saved $p; return $true }
        if ($mode -eq 'file') { Remove-Item -LiteralPath $p -Force; return $true }
    }
    # A receipt without the details (first 1.3.9 test builds): read from the saved copy what the line said before.
    if (!$mode) { $mode = 'line'; if ($hasCopy) { $o = FindVanaIgnore (ReadIniBytes $saved).Text; if ($o.Key -ge 0) { $mode = 'value'; $was = $o.Lines[$o.Key].TrimEnd("`r", "`n") } elseif ($o.Head -lt 0) { $mode = 'section' } } }
    $f = ReadIniBytes $p; $at = FindVanaIgnore $f.Text -Zero; $lines = $at.Lines; $key = $at.Key
    if ($key -lt 0) { return $false }
    if ($mode -eq 'value' -and $was) { $c = $lines[$key].TrimEnd("`r", "`n"); $lines[$key] = $was + $lines[$key].Substring($c.Length) }
    else {
        $lines.RemoveAt($key)
        # A section Install added and that holds nothing else goes too, when it is the last thing in the file.
        if ($mode -in 'section', 'file' -and $at.Head -eq $lines.Count - 1 -and $lines[$at.Head].TrimEnd("`r", "`n") -match '^\s*\[graphics\]\s*$') { $lines.RemoveAt($at.Head) }
    }
    WriteIniBytes $p $f ([string]::Concat($lines)); $true
}
function ReadText($p) { if(Test-Path -LiteralPath $p){[IO.File]::ReadAllText($p)}else{''} }
function IsX64($p) {
    $s=[IO.File]::OpenRead($p);$r=[IO.BinaryReader]::new($s)
    try {if($s.Length -lt 64 -or $r.ReadUInt16() -ne 0x5A4D){return $false};$s.Position=60;$offset=$r.ReadInt32();if($offset -lt 0 -or $offset+6 -gt $s.Length){return $false};$s.Position=$offset;return ($r.ReadUInt32() -eq 0x4550 -and $r.ReadUInt16() -eq 0x8664)} finally {$r.Dispose();$s.Dispose()}
}
function SetIni([string]$text,[string]$section,[string]$key,[string]$value) {
    $lines=[Collections.Generic.List[string]]::new(); $lines.AddRange([string[]]($text -split '\r?\n'))
    $start=-1; $end=$lines.Count
    for($i=0;$i -lt $lines.Count;$i++){if($lines[$i] -match ('^\s*\['+[regex]::Escape($section)+'\]\s*$')){$start=$i;break}}
    if($start -lt 0){$lines.Add('['+$section+']');$lines.Add($key+'='+$value);return ($lines -join "`r`n")}
    for($i=$start+1;$i -lt $lines.Count;$i++){if($lines[$i] -match '^\s*\['){$end=$i;break}}
    for($i=$start+1;$i -lt $end;$i++){if($lines[$i] -match ('^\s*'+[regex]::Escape($key)+'\s*=')){$lines[$i]=$key+'='+$value;return ($lines -join "`r`n")}}
    $lines.Insert($end,$key+'='+$value);return ($lines -join "`r`n")
}
function SafePath($base,$relative) {
    if([IO.Path]::IsPathRooted($relative)){throw 'Absolute path in package or receipt.'}
    $prefix=[IO.Path]::GetFullPath($base).TrimEnd('\')+'\';$p=[IO.Path]::GetFullPath((Join-Path $base $relative))
    if(!$p.StartsWith($prefix,[StringComparison]::OrdinalIgnoreCase)){throw 'Path escapes installation.'}
    $part=$p
    while($part -and $part.Length -ge $base.Length){if((Test-Path -LiteralPath $part) -and ((Get-Item -LiteralPath $part -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)){throw "Linked path is not supported: $part"};$part=Split-Path $part -Parent}
    return $p
}
$root=(Resolve-Path -LiteralPath $Target).Path
$manifest=Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot 'manifest.json') | ConvertFrom-Json
foreach($entry in $manifest.Files.PSObject.Properties){if((Hash (SafePath $PSScriptRoot $entry.Name)) -ne $entry.Value){throw "Package is damaged: $($entry.Name)"}}
if($Action -ne 'Check' -and @(Get-Process pol,xiloader*,phoenix-loader,horizon-loader,dlss5-feed-host64,Windower,VanaCore -ErrorAction SilentlyContinue).Count){throw 'Close all FFXI / PlayOnline / VanaCore sessions, the Windower launcher and feeder hosts first.'}
# Windower's settings.xml may carry an XML 1.1 declaration, which .NET's XmlDocument refuses; it is parsed as 1.0
# and written back with its own declaration. Windower reads either.
function ReadWindowerXml([string]$p){
    $text=[IO.File]::ReadAllText($p);$decl='<?xml version="1.0" encoding="utf-8"?>'
    if($text.TrimStart([char]0xFEFF) -match '^(<\?xml[^>]*\?>)'){$decl=$Matches[1]}
    $doc=New-Object Xml.XmlDocument;$doc.LoadXml(($text.TrimStart([char]0xFEFF) -replace '^<\?xml[^>]*\?>',''))
    $head=[byte[]]::new(3);$s=[IO.File]::OpenRead($p);try{$n=$s.Read($head,0,3)}finally{$s.Dispose()}
    return @{Doc=$doc;Decl=$decl;Bom=($n -eq 3 -and $head[0] -eq 0xEF -and $head[1] -eq 0xBB -and $head[2] -eq 0xBF)}
}
function WindowerXmlText($x){
    $sw=New-Object IO.StringWriter;$ws=New-Object Xml.XmlWriterSettings;$ws.Indent=$true;$ws.IndentChars='  ';$ws.OmitXmlDeclaration=$true;$ws.NewLineChars="`r`n"
    $w=[Xml.XmlWriter]::Create($sw,$ws);try{$x.Doc.Save($w)}finally{$w.Dispose()}
    return $x.Decl+"`r`n"+$sw.ToString()
}
function WriteWindowerXml($p,$x){[IO.File]::WriteAllText($p,(WindowerXmlText $x),[Text.UTF8Encoding]::new([bool]$x.Bom))}
if($Action -eq 'Restore'){
    if(!$Backup){throw 'Specify -Backup with the backup directory printed after installation.'}
    $receipt=Get-Content -Raw -LiteralPath (Join-Path $Backup 'receipt.json') | ConvertFrom-Json
    if("$($receipt.Target)".TrimEnd('\') -ne $root.TrimEnd('\')){throw 'Backup belongs to another folder.'}
    if($receipt.VanaCore){foreach($i in $receipt.VanaCore.Inis){$n=$(if($i -is [string]){$i}else{"$($i.Name)"});if(!$n -or $n -match '[\\/:*?"<>|]' -or $n -notmatch '\.ini$'){throw 'Unexpected VanaCore profile name in receipt.'}}}
    # ReShade, OptiScaler and the feeder rewrite their own settings files when the game or Test.cmd runs, so a changed
    # one is expected: Restore keeps that copy under FFXI-Clarity-removed-*\changed-settings\ and carries on.
    $ownSettings='^(ReShade\.ini|host64\\ReShade\.ini|host64\\OptiScaler\.ini|dlss5-feed\.cfg|FFXI-Clarity\.ini|ReshadeEffectShaderToggler\.ini|FFXI-Clarity-multibox\\off\\ReShade\.ini|FFXI-Clarity-multibox\\off\\Off\.ini|dgVoodoo\.conf|presets\\[^\\]+\.ini)$'
    # dgVoodoo.conf (dgVoodooCpl, Phoenix launcher) and the presets (ReShade saves them) are rewritten the same way.
    # Where a file stands: 'installed' (as Install left it), 'done' (already as it was before Install, which is what a
    # Restore that was interrupted leaves behind, so running it again finishes the job) or 'changed'.
    function RestoreState($p,$e){
        if(Test-Path -LiteralPath $p -PathType Leaf){$h=Hash $p;if($h -eq $e.After){return 'installed'};if($e.Before -and $h -eq $e.Before){return 'done'};return 'changed'}
        if($e.Before){return 'changed'};'done'
    }
    foreach($e in $receipt.Files){$p=SafePath $root $e.Path;if(Test-Path -LiteralPath $p -PathType Container){throw "A folder is in the place of a file; restore stopped without writes: $($e.Path)"};if((RestoreState $p $e) -eq 'changed' -and $e.Path -notmatch $ownSettings){throw "Changed since installation; restore stopped without writes: $($e.Path)"};if($e.Before -and (Hash (SafePath $Backup $e.Path)) -ne $e.Before){throw 'Backup hash mismatch.'}}
    # Retail game-folder files: plain names only, checked like the rest before anything is written.
    $gameFiles=@();if($receipt.Game){$gameFiles=@($receipt.Game.Files)}
    foreach($e in $gameFiles){if($e.Path -match '[\\/:]'){throw 'Unexpected game-folder path in receipt.'};$p=Join-Path $receipt.Game.Dir $e.Path;if(Test-Path -LiteralPath $p -PathType Container){throw "A folder is in the place of a file; restore stopped without writes: $p"};if((RestoreState $p $e) -eq 'changed' -and $e.Path -ne 'dgVoodoo.conf'){throw "Changed since installation; restore stopped without writes: $p"};if($e.Before -and (Hash (SafePath $Backup "game\$($e.Path)")) -ne $e.Before){throw 'Backup hash mismatch.'}}
    $retired=Join-Path $root ('FFXI-Clarity-removed-'+[guid]::NewGuid().ToString('N'))
    foreach($e in $receipt.Files){$p=SafePath $root $e.Path;if((RestoreState $p $e) -eq 'done'){continue};$here=Test-Path -LiteralPath $p;if($e.Before){if($here -and (Hash $p) -ne $e.After){$keep=SafePath $retired "changed-settings\$($e.Path)";[void][IO.Directory]::CreateDirectory((Split-Path $keep -Parent));Copy-Item -LiteralPath $p -Destination $keep};PutFile (SafePath $Backup $e.Path) $p}elseif($here){$dest=SafePath $retired $e.Path;[void][IO.Directory]::CreateDirectory((Split-Path $dest -Parent));Move-Item -LiteralPath $p -Destination $dest}}
    foreach($e in $gameFiles){$p=Join-Path $receipt.Game.Dir $e.Path;$state=RestoreState $p $e;if($state -eq 'done'){continue};if($state -eq 'changed' -and (Test-Path -LiteralPath $p -PathType Leaf)){$keep=SafePath $retired "changed-settings\game\$($e.Path)";[void][IO.Directory]::CreateDirectory((Split-Path $keep -Parent));Copy-Item -LiteralPath $p -Destination $keep};if($e.Before){PutFile (SafePath $Backup "game\$($e.Path)") $p}elseif(Test-Path -LiteralPath $p){$dest=SafePath $retired "game\$($e.Path)";[void][IO.Directory]::CreateDirectory((Split-Path $dest -Parent));Move-Item -LiteralPath $p -Destination $dest}}
    Write-Output $(if(Test-Path -LiteralPath $retired){"Restored original files. Newly added files were retained in $retired"}else{'Restored original files. Nothing had to be moved aside: the files were already as before this installation.'})
    $again=$false
    # A finished backup is marked, so the setup window and the note below know which ones are still to do.
    function RestoreDone{
        if($again){return}
        [IO.File]::WriteAllText((Join-Path $Backup 'restored.txt'),"Restored. This backup has been put back; it is kept only as a copy.`r`n")
        $left=@(Get-ChildItem -LiteralPath $root -Directory -Filter 'FFXI-Clarity-backup-*' | Where-Object {$_.FullName.TrimEnd('\') -ne $Backup.TrimEnd('\') -and (Test-Path -LiteralPath (Join-Path $_.FullName 'receipt.json')) -and !(Test-Path -LiteralPath (Join-Path $_.FullName 'restored.txt'))} | Sort-Object CreationTime -Descending)
        if($left.Count){Write-Output "NOTE: Install was run more than once here. This backup undid one run; $($left.Count) other backup folder(s) have not been restored yet. If Clarity's files are still in the game folder, restore those too, newest first: $(($left | ForEach-Object FullName) -join ', ')"}
    }
    # Only what Install did to a VanaCore profile is taken back; the launcher owns the rest of the file.
    if($receipt.VanaCore){
        foreach($i in $receipt.VanaCore.Inis){
            $n=$(if($i -is [string]){$i}else{"$($i.Name)"});$p=Join-Path $receipt.VanaCore.Dir $n
            if(!(Test-Path -LiteralPath $p -PathType Leaf)){continue}
            try{if(Undo-VanaIgnore $p $i (Join-Path $Backup "vanacore-profile-$n")){Write-Output "VanaCore profile $n`: d3d8.ignore is back as it was before Install."}}
            catch{$again=$true;Write-Output "VanaCore profile $n could not be changed ($($_.Exception.Message)). Everything else was restored. Close whatever has the file open (or clear its read-only mark) and run Restore.cmd again with the same backup."}
        }
    }
    # Windower rewrites settings.xml whenever its launcher saves, so a whole-file hash would block every restore.
    # Only the elements Install set are put back, and only while they still hold the value Install wrote.
    if($receipt.Windower){
        $ws=$receipt.Windower.Settings
        if(!(Test-Path -LiteralPath $ws)){Write-Output "Windower settings.xml not found at $ws; nothing to restore there. The original is in $(Join-Path $Backup 'windower-settings.xml').";RestoreDone;return}
        try{$x=ReadWindowerXml $ws}catch{Write-Output "Windower settings.xml could not be read ($($_.Exception.Message)). Everything else was restored. Open and close the Windower launcher, then run Restore.cmd again with the same backup. The original file is in $(Join-Path $Backup 'windower-settings.xml').";return}
        $put=0
        foreach($pr in $receipt.Windower.Profiles){
            $node=@($x.Doc.SelectNodes('/settings/profile') | Where-Object {$_.GetAttribute('name') -eq $pr.Name})[0]
            $label=$(if($pr.Name){"'$($pr.Name)'"}else{'(default)'})
            if(!$node){Write-Output "Windower profile $label no longer exists; skipped.";continue}
            foreach($s in $pr.Set){
                $el=$node.SelectSingleNode($s.Element)
                # Already as before Install (a Restore run for the second time): nothing to do and nothing to say.
                if(($null -eq $s.Before -and !$el) -or ($el -and $null -ne $s.Before -and $el.InnerText -eq $s.Before -and "$($s.Before)" -ne "$($s.After)")){continue}
                if(!$el -or $el.InnerText -ne $s.After){Write-Output "Windower profile $label`: <$($s.Element)> was changed after installation; kept as it is.";continue}
                if($null -eq $s.Before){[void]$node.RemoveChild($el)}else{$el.InnerText=$s.Before};$put++
            }
        }
        if($put){WriteWindowerXml $ws $x;Write-Output "Windower settings.xml: the profile values Install set were put back. The original file is also in $(Join-Path $Backup 'windower-settings.xml')."}
    }
    RestoreDone
    return
}
if(!@(Get-ChildItem -LiteralPath $root -File -Filter '*.exe').Count){throw 'Choose the folder containing the FFXI loader/game executable, not the launcher download directory.'}
$problems=[Collections.Generic.List[string]]::new()
# A launcher's own install folder (HorizonXI's %LOCALAPPDATA%\HorizonXI_Launcher, any Squirrel-installed launcher with
# Update.exe and app-* folders) has executables but never starts the game, so an install there changes nothing in game
# (2026-10-24 report). Refused only when no known FFXI loader is beside them: a folder with a custom loader still installs.
$hasLoader=@('pol.exe','xiloader.exe','horizon-loader.exe','ashita-cli.exe','phoenix-loader.exe' | Where-Object {Test-Path -LiteralPath (Join-Path $root $_)}).Count -gt 0
$horizonLauncher=Test-Path -LiteralPath (Join-Path $root 'HorizonXI-Launcher.exe')
$squirrel=(Test-Path -LiteralPath (Join-Path $root 'Update.exe')) -and @(Get-ChildItem -LiteralPath $root -Directory -Filter 'app-*' -ErrorAction SilentlyContinue).Count -gt 0
if(!$hasLoader -and ($horizonLauncher -or $squirrel)){
    $hint=$(if($horizonLauncher){' For HorizonXI that is %LOCALAPPDATA%\HorizonXI\Game\bootloader, the folder holding horizon-loader.exe.'}else{''})
    $problems.Add("$root is a launcher's own install folder, not the folder the game starts from, so nothing installed here would reach the game. Extract the package into the bootloader folder that holds the game loader (horizon-loader.exe, xiloader.exe, phoenix-loader.exe or pol.exe) and run Check.cmd there.$hint")
}
# An Ashita root (Ashita-cli.exe, Ashita.dll, addons\, config\, bootloader\) also has an executable, but the game process
# is the loader in its bootloader\ folder, which loads ReShade and dgVoodoo from there. An install in the root passed
# every check and the host self-test, and the game ran with no effect (2026-11-03 report, #20, installed four times).
# Refused only on strong evidence: no game loader in the target itself, and one in the target's own bootloader\ folder.
# Nothing is redirected or moved: the message names the folder to extract into.
$gameLoaders=@('pol.exe','xiloader.exe','horizon-loader.exe','phoenix-loader.exe')
$nestedBoot=Join-Path $root 'bootloader'
if(!@($gameLoaders | Where-Object {Test-Path -LiteralPath (Join-Path $root $_) -PathType Leaf}).Count -and (Test-Path -LiteralPath $nestedBoot -PathType Container)){
    $nestedLoaders=@($gameLoaders | Where-Object {Test-Path -LiteralPath (Join-Path $nestedBoot $_) -PathType Leaf})
    if($nestedLoaders.Count){$problems.Add("This is the Ashita / launcher root folder, not the game's bootloader folder: $root. The game starts from $nestedBoot\ (it holds $($nestedLoaders -join ', ')), so nothing installed here would reach the game. Extract the FFXI-DLSS5-Clarity-$($manifest.Version) folder inside $nestedBoot\ and run Check.cmd and Install.cmd from there.")}
}
# DLSS needs an NVIDIA RTX card (tensor cores): GTX, MX, AMD and Intel cards cannot run it, and users without one
# crashed or got nothing after installing. Any RTX adapter counts (laptops also list their Intel/AMD graphics).
# Refused only on a confirmed miss: when Windows cannot list the adapters (WMI broken, cmdlet missing), the
# registry is tried, then it is a warning. -SkipGpuCheck overrides a wrong detection. Restore is never gated.
$gpuNote=$null;$gpus=@()
if(!$SkipGpuCheck){
    try{$gpus=@(Get-CimInstance -ClassName Win32_VideoController -ErrorAction Stop | ForEach-Object {$_.Name} | Where-Object {$_})}catch{}
    if(!$gpus.Count){try{$gpus=@(Get-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}\0*' -ErrorAction SilentlyContinue | ForEach-Object {$_.DriverDesc} | Where-Object {$_})}catch{}}
    if(!$gpus.Count){$gpuNote='Windows did not report a graphics card, so it was not checked. This only works on an NVIDIA RTX card (GTX, AMD and Intel cards cannot run DLSS).'}
    elseif(!@($gpus | Where-Object {$_ -match '\bRTX\b'}).Count){
        $msg="This needs an NVIDIA RTX graphics card. DLSS runs on RTX cards only; GTX, AMD and Intel cards cannot run it. Found: $(($gpus | Select-Object -Unique) -join ', ')."
        if(@($gpus | Where-Object {$_ -match 'Basic (Display|Render)'}).Count){$msg+=' "Microsoft Basic Display Adapter" means no graphics driver is installed: if you have an RTX card, install the NVIDIA driver, then run Check.cmd again.'}
        else{$msg+=' This PC cannot use FFXI-DLSS5-Clarity. (If the card above is wrong, see README.md, Troubleshooting.)'}
        $problems.Add($msg)
    }
}
# An existing reshade-shaders\ that already carries the feeder effect is the active preset's effect root
# (a played-on setup keeps LumeniteFX and the feeder effect there). It stays the root. Only the feeder
# effect has to match the shipped dlss5-feed.addon32 (same Feeder release), so one from another release is
# replaced (backed up, restorable). VORT and the package's own ffxi-clarity-shaders\ copy are installed
# beside it and are never required inside reshade-shaders\ (1.2.0 demanded all 23 files there and refused
# the very setup this package was tuned on).
$reuseShaders=$false;$staleFeed=$false;$oldVort=$false
$existingFeed=SafePath $root 'reshade-shaders\Shaders\DLSS5_Feed.fx'
$feedEntry='payload\ffxi-clarity-shaders\Shaders\DLSS5_Feed.fx'
if(Test-Path -LiteralPath $existingFeed){
    $reuseShaders=$true
    if((Hash $existingFeed) -ne $manifest.Files.$feedEntry){$staleFeed=$true}
    # A VORT already in that root is used as it is: a second VORT on the search path makes both copies'
    # includes ambiguous (X3067 'PostProcessVS', 'SRGBToLin'), and the older copy fails to compile on every start.
    $oldVort=Test-Path -LiteralPath (SafePath $root 'reshade-shaders\Shaders\vort_Motion.fx')
}
$runtime=@{};$runtimeNotes=[Collections.Generic.List[string]]::new()
# The neural forwarder ships in payload (GPL, the tested 2026-09-20 build; see tools\known-good.json); NVIDIA's two runtimes are user-supplied.
# A file in Dependencies\ is the one the user just supplied, so it replaces a different copy in host64\ (backed up).
# Before 1.2.5 host64\ always won, and a corrected DLL put in Dependencies\ was silently ignored.
foreach($name in @('nvngx_dlss.dll','nvngx_dlssnr.dll')){
    $installed=SafePath $root ('host64\'+$name);$supplied=Join-Path $PSScriptRoot ('Dependencies\'+$name)
    if(Test-Path -LiteralPath $supplied){
        $runtime[$name]=$supplied
        if((Test-Path -LiteralPath $installed) -and (Hash $installed) -ne (Hash $supplied)){$runtimeNotes.Add("Dependencies\$name differs from host64\$name`: Install replaces it with the one in Dependencies\ (backed up; Restore.cmd puts it back).")}
    }elseif(Test-Path -LiteralPath $installed){$runtime[$name]=$installed}else{$problems.Add("Supply Dependencies\$name (see README.md, Requirements)")}
    if($runtime.ContainsKey($name) -and !(IsX64 $runtime[$name])){$problems.Add("$name must be a valid x64 DLL.")}
}
# nvngx_dlssnr.dll comes in two builds that both say 310.8.0. NVIDIA's signed original creates the neural feature on
# RTX 50 only: on RTX 20/30/40 it fails (OptiScaler.log: create 0xBAD00001 FAIL_FeatureNotSupported) and the game
# silently gets DLAA alone. The modified build (RenoDX Discord) runs on RTX 20/30/40; editing it broke NVIDIA's
# signature, which is how an unknown copy is told apart. The tested copy (played on, RTX 4060) and a copy that
# failed this way on an RTX 4070 Ti (2026-10-19 report; the tested copy fixed it) are recognised by hash, so the
# common cases do not depend on the signature cmdlet being available.
$testedDlssNr='8270B350CD82DE5CE89806872CDD6B6A9249B80836B91BBEB3573470744CC206'
$originalDlssNr=@('E16BCF15E16E13F527491CDF7845B2FE6521A738D8F7C9C721866A8496E1FC8E')
# Started from PowerShell 7 (or a tool that inherits its environment), Windows PowerShell gets PowerShell 7's module
# paths and cannot autoload Get-AuthenticodeSignature; 1.2.5 then silently treated NVIDIA's original as unknown.
# Loading the module from this PowerShell's own folder works either way.
try{Import-Module (Join-Path $PSHOME 'Modules\Microsoft.PowerShell.Security\Microsoft.PowerShell.Security.psd1') -ErrorAction Stop}catch{}
function DlssNrBuild([string]$p){
    $h=Hash $p
    if($h -eq $testedDlssNr){return 'tested'};if($h -in $originalDlssNr){return 'original'}
    try{$status=[string](Get-AuthenticodeSignature -LiteralPath $p -ErrorAction Stop).Status}catch{return 'unknown'}
    if($status -eq 'Valid'){return 'original'};if($status -eq 'HashMismatch'){return 'modified'};return 'unknown'
}
# GeForce RTX x0x0 names the generation; Blackwell workstation cards are RTX 50 class. Other names (TITAN RTX,
# RTX A4000, RTX 5000 Ada) are not guessed, and no refusal is based on them.
$rtx50=@($gpus | Where-Object {$_ -match 'GeForce RTX 50\d0|Blackwell'}).Count -gt 0
$rtxOlder=@($gpus | Where-Object {$_ -match 'GeForce RTX [234]0\d0'} | Select-Object -Unique)
if($runtime.ContainsKey('nvngx_dlssnr.dll') -and !$rtx50){
    $dlssNrFile=$(if($runtime['nvngx_dlssnr.dll'].StartsWith($PSScriptRoot,[StringComparison]::OrdinalIgnoreCase)){'Dependencies\nvngx_dlssnr.dll'}else{'host64\nvngx_dlssnr.dll'})
    $build=DlssNrBuild $runtime['nvngx_dlssnr.dll']
    $fix='Get the modified nvngx_dlssnr.dll for RTX 20/30/40 (see README.md, Requirements), put it in Dependencies\ and run Check.cmd again: Install then replaces the one in host64\ (backed up).'
    if($build -eq 'original' -and $rtxOlder.Count){
        $msg="$dlssNrFile is NVIDIA's original build, which runs the neural pass on RTX 50 cards only. On your $($rtxOlder -join ', ') DLSS 5 would silently do nothing (DLAA only). $fix"
        if($AllowDlaaOnly){$runtimeNotes.Add("WARNING: $msg Installing anyway (-AllowDlaaOnly).")}else{$problems.Add("$msg To install for DLAA only, run Install.cmd -AllowDlaaOnly.")}
    }
    elseif($build -eq 'original'){$runtimeNotes.Add("WARNING: $dlssNrFile is NVIDIA's original build, which runs the neural pass on RTX 50 cards only. On an RTX 20/30/40 card you get DLAA only. $fix")}
    elseif($build -ne 'tested' -and $rtxOlder.Count){$runtimeNotes.Add("$dlssNrFile is not the tested build. If the neural pass does not run (no 'DLSS-NR cost' lines in host64\OptiScaler.log), see README.md, Troubleshooting.")}
}
$preserveWrappers=@{};$replacedWrappers=[Collections.Generic.List[string]]::new()
# dgVoodoo 2.87.2 and 2.87.5 both carry FileVersion 4.8.2.134. 1.2.x shipped 2.87.2, which crashes on start-up
# (access violation at d3d8.dll+0xa33cc while the device is created) on RTX 50 PCs with a second adapter, and
# "replaced" a launcher's working 2.87.5 with it (#11, #12). 2.87.5 is shipped now; 2.87.2 is replaced like any
# other build, with its own message. Matched by exact bytes, not spoofable version metadata.
$knownD3d8=@()
$crashingD3d8=@('85284D3024D6AD7D4B4154CD96B97E0D64F28F6A0F7AD490E5BE70D626F62604')
# Another build of the same wrapper (a launcher's or another mod's dgVoodoo / ReShade) is replaced by the tested
# one and backed up like any replaced file. Metadata only decides "same product" here, never "keep it": a file
# that is some other wrapper is still never overwritten. 1.2.1 refused every other dgVoodoo / ReShade build.
foreach($pair in @(@('d3d8.dll','dgVoodoo'),@('dxgi.dll','ReShade'),@('host64\dxgi.dll','ReShade'))){
    $p=SafePath $root $pair[0]
    if(Test-Path -LiteralPath $p){
        $hash=Hash $p
        if($hash -eq $manifest.Files.('payload\'+$pair[0])){$preserveWrappers[$pair[0]]=$true}
        elseif($pair[0] -eq 'd3d8.dll' -and $hash -in $knownD3d8){$preserveWrappers[$pair[0]]=$true}
        elseif($pair[0] -eq 'd3d8.dll' -and $hash -in $crashingD3d8){$replacedWrappers.Add('Existing d3d8.dll is dgVoodoo 2.87.2 (shipped by Clarity 1.2.x), which crashes on start-up on some RTX 50 PCs: Install replaces it with dgVoodoo 2.87.5 (backed up; Restore.cmd puts it back).')}
        else{
            $v=(Get-Item -LiteralPath $p).VersionInfo
            if($v.ProductName -eq $pair[1]){$replacedWrappers.Add("Existing $($pair[0]) is $($pair[1]) $($v.ProductVersion), not the tested build: Install replaces it with the tested one (backed up; Restore.cmd puts it back).")}
            else{$problems.Add("Existing $($pair[0]) is not $($pair[1]), so it belongs to another graphics wrapper or mod and is never overwritten. Move it out of $root (keep a copy to switch back), then run Check.cmd again.")}
        }
    }
}
# dgVoodoo.conf: a text config set to anything but D3D11 FL11 is switched to it (backed up). Only the binary form,
# which this script cannot edit safely, still needs dgVoodooCpl.exe.
# VRAM is the memory of dgVoodoo's emulated card: 256 MB when the key is missing. The 4096x4096 3D buffer this package
# needs takes about 128 MB of that, and in a crowded zone FFXI's next dynamic vertex buffer no longer fits:
# CreateVertexBuffer fails, FFXiMain does not check the result and crashes at ffximain.dll+0x43ee6 (2026-10-24 report,
# RTX 5070 Ti, HorizonXI). Every played-on setup had 1-4 GB. A missing or smaller value is raised to 2048 MB (backed up);
# a larger one is kept. Up to 1.3.1 the config written for a folder without one had no VRAM line at all.
$dg=ReadText (SafePath $root 'dgVoodoo.conf');$dgFixed=$null;$dgApiFixed=$false;$dgVram=$null;$dgVramRaised=$false
$minVram=1024;$setVram=2048
function DgVram([string]$text){if($text -match '(?im)^\s*VRAM\s*=\s*(\d+)\s*(GB|MB)?\s*$'){$n=[int]$Matches[1];if($Matches[2] -eq 'GB'){$n*=1024};return $n};return $null}
if($dg -and $dg -notmatch '(?im)^\s*OutputAPI\s*=\s*d3d11_fl11_0\s*$'){
    if($dg -match '(?im)^\s*OutputAPI\s*='){$dgFixed=$dg -replace '(?im)^(\s*OutputAPI\s*=)[^\r\n]*','${1} d3d11_fl11_0';$dgApiFixed=$true}
    elseif($dg -match '(?im)^\s*\[General\]\s*$'){$dgFixed=SetIni $dg 'General' 'OutputAPI' 'd3d11_fl11_0';$dgApiFixed=$true}
    else{$problems.Add('dgVoodoo.conf is not a text config this installer can edit. Run dgVoodooCpl.exe, set Output API to "Direct3D 11 (feature level 11.0)", MSAA off and VRAM 2048 MB (DirectX tab), Apply, then run Check.cmd again.')}
}
if($dg -and ($dgApiFixed -or $dg -match '(?im)^\s*OutputAPI\s*=\s*d3d11_fl11_0\s*$')){
    $dgVram=DgVram $dg
    if($null -eq $dgVram -or $dgVram -lt $minVram){$dgFixed=SetIni $(if($dgFixed){$dgFixed}else{$dg}) 'DirectX' 'VRAM' "$setVram";$dgVramRaised=$true}
}
$conflicts=@(Get-ChildItem -LiteralPath (Join-Path $root 'host64') -File -ErrorAction SilentlyContinue | Where-Object {$_.Name -match '^(renodx-dlss.*|deep-fried-chicken.*)\.addon64$'})
foreach($c in $conflicts){$problems.Add("host64\$($c.Name) is another neural consumer (RenoDX / Deep Fried Chicken) and would fight OptiScaler for the neural pass. Move it out of host64 (put it back to switch back), then run Check.cmd again.")}
# Windower 4 writes FFXI's background (3D) resolution as window size x <supersampling>, 1.0 unless set, so the
# 3D scene is drawn at the swapchain's own size. The Shader Toggler's RESOLUTION match then fires inside the
# scene instead of on the scale-down to the screen (Ashita's 4096x4096 keeps the two apart): effects land
# mid-scene, characters blink and lose shading, nameplates and tunnel shadows move with draw order, and the
# DLSS feed rebuilds every few seconds. Supersampling above 1 restores the split, bump mapping on matches the
# Ashita setup the toggler list was taken from, and the depth filter follows the (non-square) 3D size. The
# launcher rewrites the registry from settings.xml on every start, so only settings.xml is edited.
# Found automatically when the bootloader folder sits inside the Windower folder; otherwise pass -Windower
# (retail: the PlayOnline folder holding pol.exe is the target, and Windower lives elsewhere).
$win=$null
# Multiboxing: Windower profiles named in -OffProfile run without Clarity (rally510's request: effects on the main
# window only). One pol.exe / loader folder serves every account, so nothing on disk can tell the windows apart;
# ReShade reads RESHADE_BASE_PATH_OVERRIDE when the game window opens, and FFXI-Clarity-multibox\Run-ClarityOff.cmd
# sets it to a folder with no effects and no add-ons (so no DLSS feed and no helper). Install writes one
# "Start <profile> - Clarity off.cmd" per named profile. Those profiles are left out of the settings.xml changes and
# of the one-3D-size rule below, because ReShade's depth filter only matters where the effects run.
# Names are separated by commas, as the README shows. The setup window separates them with | instead (a profile name
# can hold a comma, never a |), and one | anywhere means: split on | only.
$offSplit=$(if(@($OffProfile | Where-Object {"$_".Contains('|')}).Count){'\|'}else{','})
$offNames=@($OffProfile | ForEach-Object {"$_" -split $offSplit} | ForEach-Object {$_.Trim()} | Where-Object {$_} | Select-Object -Unique)
$offStarts=@()
# Where Windower starts a profile's <executable> (pol.exe when unset), in the launcher's own order: the path as
# given, then beside Windower, then the PlayOnline install folder from the registry (retail).
function WindowerExe([string]$exe,[string]$winDir){
    if([IO.Path]::IsPathRooted($exe)){return [IO.Path]::GetFullPath($exe)}
    $beside=[IO.Path]::GetFullPath((Join-Path $winDir $exe));if(Test-Path -LiteralPath $beside){return $beside}
    foreach($k in 'PlayOnlineUS','PlayOnlineEU','PlayOnline'){
        $pol=(Get-ItemProperty -Path "HKLM:\SOFTWARE\WOW6432Node\$k\InstallFolder" -ErrorAction SilentlyContinue).'1000'
        if($pol){$p=[IO.Path]::GetFullPath((Join-Path $pol $exe));if(Test-Path -LiteralPath $p){return $p}}
    }
    return $beside
}
# File name of the launcher Install writes for an -OffProfile profile (characters Windows refuses in a file name become _).
# The start scripts raise themselves to administrator, so nothing in their text or file name may be left to cmd's
# parser: these characters are refused in a profile name and in the folder paths, and never appear in a file name.
$cmdBadName='[&|<>^!%"\x00-\x1F]|\\$'
$cmdBadPath='[&^!%"\x00-\x1F]'
function LauncherFile([string]$n){($n -replace '[\\/:*?"<>|&^!%(),;=''`\x00-\x1F]','_').Trim()}
function OffLauncherName([string]$n){"Start $(LauncherFile $n) - Clarity off.cmd"}
function OnLauncherName([string]$n){"Start $(if($n){LauncherFile $n}else{'default profile'}) - Clarity on.cmd"}
# Ashita: with -Ashita <folder holding Ashita-cli.exe>, -OffProfile names boot profiles (config\boot\<name>.ini) instead.
# Ashita-cli.exe asks for administrator rights like Windower does, so those accounts get the same kind of start script.
$ashitaOff=@();$ashitaDir=$null
if($Ashita){
    $Ashita=CleanPath $Ashita;$ashitaNames=@($offNames | ForEach-Object {$_ -replace '(?i)\.ini$',''});$offNames=@()
    if(!(Test-Path -LiteralPath (Join-Path $Ashita 'Ashita-cli.exe'))){$problems.Add("No Ashita-cli.exe in $Ashita. Pass the Ashita folder itself with -Ashita.")}
    else{
        $ashitaDir=(Resolve-Path -LiteralPath $Ashita).Path.TrimEnd('\')
        foreach($n in $ashitaNames){
            if($n -match $cmdBadName){$problems.Add("-OffProfile `"$n`": a profile name with a double quote, % ^ ! & | < > or a backslash at the end cannot be started from a .cmd file. Rename $n.ini in Ashita's config\boot folder, then run Check.cmd again.")}
            elseif("$root|$ashitaDir" -match $cmdBadPath){$problems.Add("-OffProfile: the game folder or the Ashita folder has a character in its path that a .cmd file cannot carry (& ^ ! % or a double quote). Move or rename that folder, then run Check.cmd again.")}
            elseif(!(Test-Path -LiteralPath (Join-Path $ashitaDir "config\boot\$n.ini") -PathType Leaf)){$problems.Add("-OffProfile `"$n`" is not an Ashita profile: there is no $n.ini in $ashitaDir\config\boot. Profiles there: $((@(Get-ChildItem -LiteralPath (Join-Path $ashitaDir 'config\boot') -Filter '*.ini' -File -ErrorAction SilentlyContinue | ForEach-Object BaseName) | ForEach-Object {"'$_'"}) -join ', ').")}
            elseif(@($ashitaNames | Where-Object {(OffLauncherName $_) -eq (OffLauncherName $n)}).Count -gt 1){$problems.Add("-OffProfile `"$n`": its start script would get the same file name as another profile's ($(OffLauncherName $n)). Rename one of the two profiles, then run Check.cmd again.")}
            else{$ashitaOff+=$n}
        }
    }
}
# Launchers without account profiles (PlayOnline, HorizonXI, CatsEyeXI): -OffProgram names the launcher itself (several:
# separated by |). Its start script opens that launcher with Clarity off, so every game window it starts runs without it.
function ProgramLabel([string]$exe){$b=[IO.Path]::GetFileNameWithoutExtension($exe);if($b -ieq 'pol'){'PlayOnline'}else{$b}}
function NeedsAdmin([string]$exe){try{[Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes($exe)) -match 'requireAdministrator|highestAvailable'}catch{$false}}
$offPrograms=@()
foreach($e in @($OffProgram | ForEach-Object {"$_" -split '\|'} | ForEach-Object {CleanPath $_} | Where-Object {$_} | Select-Object -Unique)){
    if(!(Test-Path -LiteralPath $e -PathType Leaf)){$problems.Add("-OffProgram: there is no $e. Pass the full path of the launcher you start your alts with.")}
    elseif("$root|$e" -match $cmdBadPath){$problems.Add("-OffProgram: the game folder or $e has a character in its path that a .cmd file cannot carry (& ^ ! % or a double quote). Move or rename that folder, then run Check.cmd again.")}
    elseif(@($offPrograms | Where-Object {(OffLauncherName (ProgramLabel $_)) -eq (OffLauncherName (ProgramLabel $e))}).Count){$problems.Add("-OffProgram: $e would get the same start script name as another program. Name one launcher only.")}
    else{$offPrograms+=(Resolve-Path -LiteralPath $e).Path}
}
if(!$Windower){$up=Split-Path $root -Parent;if($up -and (Test-Path -LiteralPath (Join-Path $up 'Windower.exe')) -and (Test-Path -LiteralPath (Join-Path $up 'settings.xml'))){$Windower=$up}}
if($Windower -and !(Test-Path -LiteralPath $Windower -PathType Container)){$problems.Add("-Windower `"$Windower`" is not a folder. Pass the folder that holds Windower.exe and settings.xml (for example -Windower `"D:\Games\Windower4`").");$Windower=$null}
if($Windower){
    $winDir=(Resolve-Path -LiteralPath $Windower).Path;$winSettings=Join-Path $winDir 'settings.xml'
    if(!(Test-Path -LiteralPath (Join-Path $winDir 'Windower.exe'))){$problems.Add("No Windower.exe in $winDir. Pass the Windower 4 folder itself with -Windower.")}
    elseif(!(Test-Path -LiteralPath $winSettings)){$problems.Add("No settings.xml in $winDir. Start the Windower launcher once, close it, then run Check.cmd again.")}
    else{
        try{$winXml=ReadWindowerXml $winSettings}catch{$winXml=$null;$problems.Add("Windower settings.xml could not be read ($($_.Exception.Message)). Open and close the Windower launcher to rewrite it, then run Check.cmd again.")}
        if($winXml){
            # Windower uses a profile's <executable> as the game loader; pol.exe when unset.
            $rootPrefix=$root.TrimEnd('\')+'\';$winProfiles=@();$started=@()
            foreach($node in $winXml.Doc.SelectNodes('/settings/profile')){
                $exe=$node.SelectSingleNode('executable');$exe=$(if($exe -and $exe.InnerText.Trim()){$exe.InnerText.Trim()}else{'pol.exe'})
                $full=WindowerExe $exe $winDir;$started+=$full
                if($full.StartsWith($rootPrefix,[StringComparison]::OrdinalIgnoreCase)){
                    if($offNames -contains $node.GetAttribute('name')){$offStarts+=$node.GetAttribute('name')}else{$winProfiles+=$node}
                }
            }
            foreach($n in $offNames){
                if($n -match $cmdBadName){$problems.Add("-OffProfile `"$n`": a profile name with a double quote, % ^ ! & | < > or a backslash at the end cannot be started from a .cmd file. Rename the profile in the Windower launcher, then run Check.cmd again.")}
                elseif(@($offNames | Where-Object {(OffLauncherName $_) -eq (OffLauncherName $n)}).Count -gt 1){$problems.Add("-OffProfile `"$n`": its start script would get the same file name as another profile's ($(OffLauncherName $n)). Rename one of the two profiles in the Windower launcher, then run Check.cmd again.")}
                elseif("$root|$winDir" -match $cmdBadPath){$problems.Add("-OffProfile: the game folder or the Windower folder has a character in its path that a .cmd file cannot carry (& ^ ! % or a double quote). Move or rename that folder, then run Check.cmd again.")}
                elseif($offStarts -notcontains $n){$problems.Add("-OffProfile `"$n`" is not a Windower profile that starts a game from $root. Profiles there: $((@($winXml.Doc.SelectNodes('/settings/profile') | ForEach-Object {$_.GetAttribute('name')} | Where-Object {$_}) | ForEach-Object {"'$_'"}) -join ', '). Names must match exactly.")}
            }
            if($offStarts.Count -and !$winProfiles.Count){$problems.Add("Every Windower profile that starts a game from $root is in -OffProfile, so Clarity would run nowhere. Leave the profile of your main window out of -OffProfile.")}
            if(!$winProfiles.Count -and !$offStarts.Count){$problems.Add("No Windower profile in $winSettings starts a game from $root (they start: $(($started | Select-Object -Unique) -join ', ')). Install into the folder your profile starts: on retail the PlayOnline folder that holds pol.exe, on a private server the folder holding its loader (or set the profile's executable to the loader in this folder, for example $(Join-Path $root 'xiloader.exe'), in the Windower launcher). Then run Check.cmd again.")}
            else{
                # The launcher's last start left the window size in the registry; used when the profile has none.
                $reg=$null;foreach($k in 'PlayOnlineUS','PlayOnline','PlayOnlineEU'){$p="HKLM:\SOFTWARE\WOW6432Node\$k\SquareEnix\FinalFantasyXI";if(Test-Path $p){$reg=Get-ItemProperty $p;break}}
                $win=@{Settings=$winSettings;Profiles=@();Dir=$winDir;Off=@($offStarts | Select-Object -Unique)}
                foreach($node in $winProfiles){
                    $name=$node.GetAttribute('name');$label=$(if($name){"'$name'"}else{'(default)'})
                    $get={param($n) $e=$node.SelectSingleNode($n);if($e){$e.InnerText.Trim()}else{$null}}
                    $w=0;$h=0;[void][int]::TryParse((& $get 'width'),[ref]$w);[void][int]::TryParse((& $get 'height'),[ref]$h)
                    $set=@()
                    if($w -le 0 -or $h -le 0){
                        if($reg -and [int]$reg.'0001' -gt 0 -and [int]$reg.'0002' -gt 0){$w=[int]$reg.'0001';$h=[int]$reg.'0002';$set+=@{Element='width';Before=(& $get 'width');After="$w"},@{Element='height';Before=(& $get 'height');After="$h"}}
                        elseif(!$name -and $offNames.Count -and $winProfiles.Count -gt 1){Write-Output "Windower profile (default) has no window resolution and is left out: Clarity is set up for your named profile."; continue}
                        else{$problems.Add("Windower profile $label has no window resolution. Set it in the Windower launcher, save, close the launcher, then run Check.cmd again.");continue}
                    }
                    $ss=0.0;$ssText=& $get 'supersampling'
                    if(!$ssText -or ![double]::TryParse($ssText,[Globalization.NumberStyles]::Float,[Globalization.CultureInfo]::InvariantCulture,[ref]$ss) -or $ss -le 1.0){$ss=$SuperSampling;$set+=@{Element='supersampling';Before=$ssText;After=$ss.ToString([Globalization.CultureInfo]::InvariantCulture)}}
                    if((& $get 'bumpmapping') -ne 'true'){$set+=@{Element='bumpmapping';Before=(& $get 'bumpmapping');After='true'}}
                    # Same arithmetic as the launcher: float multiply, stored as a DWORD (rounded to even).
                    $bgW=[Convert]::ToInt32([single]([single]$w*[single]$ss));$bgH=[Convert]::ToInt32([single]([single]$h*[single]$ss))
                    $win.Profiles+=@{Name=$name;Label=$label;Node=$node;Set=$set;Width=$w;Height=$h;SS=$ss;BgW=$bgW;BgH=$bgH}
                }
                $sizes=@($win.Profiles | ForEach-Object {"$($_.BgW)x$($_.BgH)"} | Select-Object -Unique)
                if($sizes.Count -gt 1){$problems.Add("Windower profiles starting from $root would give different 3D sizes ($($sizes -join ', ')), but ReShade's depth filter in this folder can match only one. Give them the same window resolution and supersampling, point only one at this folder, or keep Clarity off on the others with -OffProfile (for example -OffProfile `"Alts`"; see README.md, Multiboxing).")}
            }
        }
    }
}
# Retail (PlayOnline / Steam; played on Steam retail 2026-10-22): Square Enix's pol.exe runs the game in its own
# process, but FFXiMain.dll is loaded from the FINAL FANTASY XI folder and its d3d8.dll import is resolved there,
# not beside pol.exe. With dgVoodoo beside pol.exe only, the game got Windows' Direct3D 8, which ReShade never
# sees. d3d8.dll and dgVoodoo.conf therefore also go into the game folder (beside pol.exe they still serve loaders
# that load d3d8.dll early). A DirectDraw wrapper beside pol.exe (dgVoodoo DDraw.dll / D3DImm.dll) puts ReShade
# into the PlayOnline menus; when PlayOnline hands over to the game its device closes, ReShade unloads the
# add-ons, the Shader Toggler does not unregister and pol.exe crashes in ntdll.dll. That wrapper is refused, and
# so are other graphics wrappers in the game folder.
if($offNames.Count -and !$Windower){$problems.Add("-OffProfile names Windower profiles, but no Windower folder was found. Pass it too, for example -Windower `"C:\Windower4`" -OffProfile `"$($offNames -join ',')`". With another launcher, start the windows that should run without Clarity through FFXI-Clarity-multibox\Run-ClarityOff.cmd instead (see README.md, Multiboxing).")}
$retail=$null
# VanaCore on the game's own Direct3D 8 loads FFXiMain.dll by its full path, so it needs the same two files in the
# FINAL FANTASY XI folder as retail. Its 3D size comes from the profile, not the registry. Install.cmd -VanaCoreIni names the
# profile (-VanaCoreIni); from Install.cmd every profile whose game starts from this folder is looked at.
$vana=$false;$vanaLoad=@()
if($VanaCoreIni -or (Test-Path -LiteralPath (Join-Path $root 'VanaCore.exe'))){
    . "$PSScriptRoot\Detection.ps1"
    $vDir=$root;$vInis=@()
    if($VanaCoreIni){
        if(![IO.Path]::IsPathRooted($VanaCoreIni)){$VanaCoreIni=Join-Path $root $VanaCoreIni}
        $vDir=Split-Path $VanaCoreIni;$vInis=@(Split-Path $VanaCoreIni -Leaf)
        # VanaCore runs on its defaults without a vanacore.ini; a named profile has to be there.
        if($vInis[0] -ne 'vanacore.ini' -and !(Test-Path -LiteralPath $VanaCoreIni -PathType Leaf)){$problems.Add("-VanaCoreIni: there is no $VanaCoreIni.");$vInis=@()}
    }else{$vInis=@(Get-Choices (Join-Path $root 'VanaCore.exe') | ForEach-Object {if($_){$_}else{'vanacore.ini'}})}
    $vHere=@(foreach($i in $vInis){
        if((Get-VanaCoreSetting $vDir $i 'client' 'retail') -eq '1'){if($VanaCoreIni){$problems.Add("-VanaCoreIni: $i starts the retail PlayOnline client (retail=1), which loads from the PlayOnline folder. Install Clarity there instead; see README.md, Retail.")};continue}
        $exe=Get-VanaCoreGame $vDir $i;if(![IO.Path]::IsPathRooted($exe)){$exe=Join-Path $vDir $exe}
        if("$([IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($exe)))".TrimEnd('\') -ne $root.TrimEnd('\')){if($VanaCoreIni){$problems.Add("-VanaCoreIni: the game of $i does not start from $root (it starts $exe). Run Check.cmd from the Clarity folder inside the folder that program is in.")};continue}
        $r=Get-VanaCoreSetting $vDir $i 'graphics' 'renderer';if(!$r){$r='d3d8'}
        [pscustomobject]@{Ini=$i;Renderer=$r.ToLowerInvariant();Game=(Get-VanaCoreGameFolder $vDir $i);Size=(Get-VanaCoreBackground $vDir $i);Window=(Get-VanaCoreSetting $vDir $i 'ffxi' 'resolution.game')}
    })
    if(!$vHere.Count -and !$VanaCoreIni -and $vInis.Count -and (Test-Path -LiteralPath (Join-Path $root 'VanaCore.exe'))){$problems.Add("VanaCore.exe is in this folder, but none of its profiles ($($vInis -join ', ')) starts the game from here: a profile with retail=1 uses the PlayOnline folder (install Clarity there), and one that names a bootloader in another folder needs Clarity in that folder (run Check.cmd there with -VanaCoreIni `"<full path of the profile>`").")}
    if($vHere.Count){
        $vana=$true
        $v8=@($vHere | Where-Object Renderer -eq 'd3d8')
        $names=($v8 | ForEach-Object Ini) -join ', '
        if(!$v8.Count){$problems.Add("VanaCore draws the game with its own renderer here ($(($vHere | ForEach-Object {"$($_.Ini): $($_.Renderer)"}) -join ', ')), so Clarity cannot work. Set the renderer to DirectX 8 (renderer=d3d8) in your launcher and run Check.cmd again, or keep it and use VanaCore's built-in DLSS (/vana, DLSS panel).")}
        elseif(@($v8 | Where-Object {!$_.Game -or !(Test-Path -LiteralPath (Join-Path $_.Game 'FFXiMain.dll'))}).Count){$problems.Add("The FINAL FANTASY XI folder (FFXiMain.dll) of this VanaCore profile was not found ($names). Start the game once from your launcher, then run Check.cmd again.")}
        elseif(@($v8 | ForEach-Object {$_.Game.ToLowerInvariant()} | Select-Object -Unique).Count -gt 1){$problems.Add("These VanaCore profiles use different FINAL FANTASY XI folders ($names). Name the one for Clarity, for example Install.cmd -VanaCoreIni `"$($v8[0].Ini)`".")}
        else{
            $retail=@{Game=$v8[0].Game}
            # VanaCore builds from 2026-12-24 on leave a d3d8.dll in the FINAL FANTASY XI folder out (d3d8.ignore, default 1).
            $vanaLoad=@($v8 | Where-Object {(Get-VanaCoreSetting $vDir $_.Ini 'graphics' 'd3d8.ignore') -ne '0'} | ForEach-Object Ini)
            foreach($i in $vanaLoad){$pf=Join-Path $vDir $i;if((Test-Path -LiteralPath $pf -PathType Leaf) -and (Get-Item -LiteralPath $pf).IsReadOnly){$problems.Add("VanaCore profile $i is marked read-only, so the d3d8.ignore=0 line cannot be added to it. Clear the mark (right-click the file, Properties, untick Read-only), then run Check.cmd again.")}}
            if(!$PSBoundParameters.ContainsKey('DepthFilter')){
                $sizes=@($v8 | ForEach-Object Size | Select-Object -Unique)
                if($sizes.Count -gt 1){$problems.Add("These VanaCore profiles draw the 3D scene at different sizes ($(($v8 | ForEach-Object {"$($_.Ini): $($_.Size)"}) -join ', ')), and Clarity can match only one. Give them the same background resolution, or name the one for Clarity, for example Install.cmd -VanaCoreIni `"$($v8[0].Ini)`".")}
                elseif($sizes[0] -match '^(\d+)x(\d+)$'){
                    $retail.BgW=[int]$Matches[1];$retail.BgH=[int]$Matches[2]
                    if($v8[0].Window -match '^\s*(\d+)\s*x\s*(\d+)\s*$'){$retail.W=[int]$Matches[1];$retail.H=[int]$Matches[2]}
                }else{$problems.Add("This VanaCore profile's background resolution is '$($sizes[0])', which follows your screen. Clarity needs a fixed size that differs from the window. Set the background resolution to 4096x4096 in your launcher (resolution.background=4096x4096 under [ffxi]), then run Check.cmd again.")}
            }
        }
    }
}
if(!$vana -and (Test-Path -LiteralPath (Join-Path $root 'pol.exe'))){
    $game=$null;$fromReg=$false
    foreach($k in 'PlayOnlineUS','PlayOnlineEU','PlayOnline'){
        $f=Get-ItemProperty -Path "HKLM:\SOFTWARE\WOW6432Node\$k\InstallFolder" -ErrorAction SilentlyContinue
        if($f -and $f.'1000' -and [IO.Path]::GetFullPath($f.'1000').TrimEnd('\') -eq $root.TrimEnd('\')){$fromReg=$true;if($f.'0001'){$game=[IO.Path]::GetFullPath($f.'0001')};break}
    }
    if(!$game -or !(Test-Path -LiteralPath (Join-Path $game 'FFXiMain.dll'))){$game=Join-Path (Split-Path $root -Parent) 'FINAL FANTASY XI'}
    if(Test-Path -LiteralPath (Join-Path $game 'FFXiMain.dll')){$retail=@{Game=(Resolve-Path -LiteralPath $game).Path}}
    elseif($fromReg){$problems.Add("$root is PlayOnline's install folder, but the FINAL FANTASY XI folder (FFXiMain.dll) was not found beside it or in the registry. Start FFXI from PlayOnline once so it finishes updating, then run Check.cmd again.")}
}
if($retail){
    $isMsDll={param($p) (Get-Item -LiteralPath $p).VersionInfo.ProductName -match 'Microsoft'}
    $ddraw=@('DDraw.dll','D3DImm.dll' | Where-Object {(Test-Path -LiteralPath (Join-Path $root $_)) -and !(& $isMsDll (Join-Path $root $_))})
    if($ddraw.Count -and !$vana){$problems.Add("$($ddraw -join ' and ') beside pol.exe $(if($ddraw.Count -gt 1){'are'}else{'is'}) DirectDraw wrapper code (for example dgVoodoo's). It puts ReShade into the PlayOnline menus, and pol.exe then crashes when PlayOnline starts FFXI. Move $($ddraw -join ' and ') out of $root (keep them to switch back), then run Check.cmd again.")}
    foreach($n in 'd3d9.dll','dxgi.dll','d3d11.dll','version.dll','dinput8.dll'){
        $p=Join-Path $retail.Game $n
        if((Test-Path -LiteralPath $p) -and !(& $isMsDll $p)){$problems.Add("$n in $($retail.Game) belongs to another graphics mod (for example DXVK, ReShade or DLSS Enabler) and takes over FFXI's rendering there. Move it out of that folder (keep it to switch back), then run Check.cmd again.")}
    }
    $gd=Join-Path $retail.Game 'd3d8.dll'
    if(Test-Path -LiteralPath $gd){
        $h=Hash $gd
        if($h -ne $manifest.Files.'payload\d3d8.dll' -and $h -notin $knownD3d8){
            if($h -in $crashingD3d8){$replacedWrappers.Add("Existing d3d8.dll in $($retail.Game) is dgVoodoo 2.87.2 (shipped by Clarity 1.2.x), which crashes on start-up on some RTX 50 PCs: Install replaces it with dgVoodoo 2.87.5 (backed up; Restore.cmd puts it back).")}
            elseif((Get-Item -LiteralPath $gd).VersionInfo.ProductName -eq 'dgVoodoo'){$replacedWrappers.Add("Existing d3d8.dll in $($retail.Game) is dgVoodoo $((Get-Item -LiteralPath $gd).VersionInfo.ProductVersion), not the tested build: Install replaces it with the tested one (backed up; Restore.cmd puts it back).")}
            else{$problems.Add("d3d8.dll in $($retail.Game) is not dgVoodoo, so it belongs to another graphics wrapper or mod and is never overwritten. Move it out of that folder (keep a copy to switch back), then run Check.cmd again.")}
        }
    }
    # FFXI draws its 3D scene at the background resolution in the registry. The FINAL FANTASY XI Config tool writes
    # it from its own settings on every save (not always 4096x4096), so the depth filter follows the registry.
    if(!$vana){foreach($k in 'PlayOnlineUS','PlayOnline','PlayOnlineEU'){
        $r=Get-ItemProperty -Path "HKLM:\SOFTWARE\WOW6432Node\$k\SquareEnix\FinalFantasyXI" -ErrorAction SilentlyContinue
        if($r -and [int]$r.'0003' -gt 0 -and [int]$r.'0004' -gt 0){$retail.BgW=[int]$r.'0003';$retail.BgH=[int]$r.'0004';$retail.W=[int]$r.'0001';$retail.H=[int]$r.'0002';break}
    }}
}
Write-Output "FFXI Clarity portable preflight: $root"
if($gpuNote){Write-Output "WARNING: $gpuNote"}
if($problems.Count){$problems | ForEach-Object {Write-Output "NEEDED: $_"};Write-Output 'Nothing was changed. Fix the NEEDED lines above and run Check.cmd again.';if($Action -eq 'Install'){throw 'No installation files changed.'};return}
$replacedWrappers | ForEach-Object {Write-Output $_}
$runtimeNotes | ForEach-Object {Write-Output $_}
if($win){
    foreach($pr in $win.Profiles){
        $what=$(if($pr.Set.Count){'Install sets '+(($pr.Set | ForEach-Object {"$($_.Element)=$($_.After)"}) -join ', ')+' (Restore.cmd puts them back)'}else{'already set'})
        Write-Output "Windower profile $($pr.Label): $($pr.Width)x$($pr.Height), 3D drawn at $($pr.BgW)x$($pr.BgH); $what."
    }
    Write-Output "ReShade.ini depth filter: Install sets $($win.Profiles[0].BgW)x$($win.Profiles[0].BgH) to match the Windower 3D size (-DepthFilter is not used with Windower)."

    # Which main profiles get a key-blocking start script, and why the others do not.
    $onStart=@();$onSeen=@{}
    foreach($pr in $win.Profiles){
        $file=OnLauncherName $pr.Name
        if("$root|$($win.Dir)" -match $cmdBadPath){Write-Output "Windower profile $($pr.Label): the game folder or the Windower folder has a character in its path that a .cmd file cannot carry (& ^ ! % or a double quote), so no key-blocking start script is written. Move or rename that folder and run Install.cmd again to get one."}
        elseif("$($pr.Name)" -match $cmdBadName){Write-Output "Windower profile $($pr.Label): its name has a character a .cmd file cannot carry (double quote, % ^ ! & | < > or a backslash at the end), so no key-blocking start script is written for it. Rename the profile in the Windower launcher and run Install.cmd again to get one."}
        elseif($onSeen.ContainsKey($file.ToLowerInvariant())){Write-Output "Windower profile $($pr.Label): its start script would get the same file name as another profile's ($file), so none is written for it. Rename one of the two profiles in the Windower launcher and run Install.cmd again."}
        else{$onSeen[$file.ToLowerInvariant()]=1;$onStart+=$pr;Write-Output "Windower keys: start profile $($pr.Label) with FFXI-Clarity-multibox\$(OnLauncherName $pr.Name), which Install writes. It starts Windower with ReShade's keyboard and mouse hooks off, so Windower console text and binds stay out of the game. Started from the Windower launcher instead, Clarity still runs but those keys can reach the game's chat line."}
    }
    foreach($n in $win.Off){Write-Output "Windower profile '$n': Clarity off. Install writes FFXI-Clarity-multibox\$(OffLauncherName $n); start that profile with it (its settings.xml values are left as they are)."}
}
foreach($n in $ashitaOff){Write-Output "Ashita profile '$n': Clarity off. Install writes FFXI-Clarity-multibox\$(OffLauncherName $n); start that account with it. Your other Ashita profiles keep Clarity on."}
foreach($e in $offPrograms){Write-Output "Launcher $(Split-Path $e -Leaf): Install writes FFXI-Clarity-multibox\$(OffLauncherName (ProgramLabel $e)). Opened with it, every game window that launcher starts runs without Clarity; opened the usual way, with Clarity."}
if((($win -and $win.Off.Count) -or $ashitaOff.Count -or $offPrograms.Count) -and (ReadText (SafePath $root 'ReShade.ini')) -match '(?im)^\s*BasePath\s*='){Write-Output "WARNING: ReShade.ini sets [INSTALL] BasePath, which ReShade reads before RESHADE_BASE_PATH_OVERRIDE: the Clarity-off launchers will not switch anything off. Remove that BasePath line to use them."}
if($retail){
    if($vana){
        Write-Output 'VanaCore: Clarity works only while the renderer is DirectX 8. Run Restore before you go back to DirectX 12, 11 or 9.'
    if($vanaLoad.Count){Write-Output "VanaCore: newer VanaCore builds skip a d3d8.dll in the FINAL FANTASY XI folder unless the profile has d3d8.ignore=0 under [graphics]. Install adds that line to $($vanaLoad -join ', ') (backed up; Restore.cmd takes it out again). If Clarity stops loading after your launcher saved the profile, run Install.cmd again."}
        if(@($v8 | Where-Object {(Get-VanaCoreSetting $vDir $_.Ini 'ffxi' 'bump_mapping') -ne '1' -and (Get-VanaCoreSetting $vDir $_.Ini 'ffxi.registry' '0017') -ne '1'}).Count){Write-Output 'VanaCore: turn bump mapping on in your launcher. The effects were set up with it on.'}
    }
    Write-Output "$(if($vana){'VanaCore'}else{'Retail PlayOnline'}): FFXI loads Direct3D 8 from $($retail.Game). Install also puts dgVoodoo's d3d8.dll and dgVoodoo.conf there (backed up; Restore.cmd takes them out again)."
    if(!$win -and !$PSBoundParameters.ContainsKey('DepthFilter') -and $retail.BgW){
        Write-Output "ReShade.ini depth filter: Install sets $($retail.BgW)x$($retail.BgH), $(if($vana){"the background resolution of this VanaCore profile. If you change it later, run"}else{"FFXI's background resolution in the registry. If you change it later (FINAL FANTASY XI Config rewrites it on every save), run"}) Install.cmd again."
        if($retail.BgW -eq $retail.W -and $retail.BgH -eq $retail.H){Write-Output "WARNING: FFXI's background resolution equals the window size ($($retail.W)x$($retail.H)), so the Shader Toggler cannot tell the 3D scene from the screen (blinking characters). Set a larger background resolution; see README.md, Retail."}
    }
}
if($dgApiFixed){Write-Output 'dgVoodoo.conf is not set to Direct3D 11 feature level 11: Install sets OutputAPI = d3d11_fl11_0 (backed up). Phoenix launcher rewrites this file every launch: set its graphics output to D3D11 there too.'}
if($dgVramRaised){Write-Output "dgVoodoo.conf gives FFXI $(if($null -eq $dgVram){'no VRAM setting, so dgVoodoo''s default of 256 MB'}else{"$dgVram MB"}) of video memory, too little next to the 4096x4096 3D buffer (crashes in crowded zones, ffximain.dll 0x43ee6): Install sets VRAM = $setVram (backed up)."}
if(!$dg){Write-Output "No dgVoodoo.conf yet: Install writes one (Direct3D 11 feature level 11, VRAM = $setVram MB)."}
Write-Output 'File prerequisites passed. GPU, driver and live rendering still require the host test and gameplay check.'
if($reuseShaders){
    if($staleFeed){Write-Output 'Existing reshade-shaders\Shaders\DLSS5_Feed.fx is from another Feeder release: Install replaces it (backed up) so it matches the shipped dlss5-feed.addon32.'}
    elseif($oldVort){Write-Output 'Existing reshade-shaders\ already has this release''s DLSS5_Feed.fx and VORT: it stays the effect root, and only textures are added from ffxi-clarity-shaders\ (a second VORT on the search path fails to compile).'}
    else{Write-Output 'Existing reshade-shaders\ already has this release''s DLSS5_Feed.fx: it stays the effect root; VORT is added from ffxi-clarity-shaders\.'}
}
$rsPeek=ReadText (SafePath $root 'ReShade.ini')
if($rsPeek -and $rsPeek -notmatch 'RESHADE_DEPTH_INPUT_IS_REVERSED='){Write-Output 'ReShade.ini has no depth orientation: Install adds RESHADE_DEPTH_INPUT_IS_REVERSED=0 (FFXI depth is not reversed; ReShade assumes reversed).'}
# Optional lighting pack: third-party shaders that may not be redistributed. Report, never fetch.
function ReportLightingPack {
    $roots=@('ffxi-clarity-shaders','reshade-shaders') | ForEach-Object {Join-Path $root $_} | Where-Object {Test-Path -LiteralPath $_}
    $has={param($n) foreach($d in $roots){if(Get-ChildItem -LiteralPath $d -Recurse -File -Filter $n -ErrorAction SilentlyContinue | Select-Object -First 1){return $true}}; return $false}
    $missing=@(); if(!(& $has 'lumenite_Kernel.fx')){$missing+='LumeniteFX'}; if(!(& $has 'Zenteon_TurboGI.fx')){$missing+='Zenteon TurboGI'}
    if($missing.Count){Write-Output "Optional lighting pack not installed ($($missing -join ', ')): presets\Clarity-Lumenite-Strong.ini needs it. See LIGHTING-EXTRAS.md."}
    else{Write-Output 'Optional lighting pack found: presets\Clarity-Lumenite-Strong.ini is ready.'}
}
if($Action -eq 'Check'){ReportLightingPack;return}
$changes=@{}
$payload=Join-Path $PSScriptRoot 'payload'
foreach($e in $manifest.Files.PSObject.Properties){if($e.Name.StartsWith('payload\')){$rel=$e.Name.Substring(8);if($preserveWrappers.ContainsKey($rel)){continue};$dest=SafePath $root $rel;if(!(Test-Path -LiteralPath $dest) -or (Hash $dest) -ne $e.Value){$changes[$rel]=@{Source=(Join-Path $PSScriptRoot $e.Name)}}}}
# The feeder effect in an existing reshade-shaders\ must be the one built with the shipped add-on.
if($staleFeed){$changes['reshade-shaders\Shaders\DLSS5_Feed.fx']=@{Source=(Join-Path $PSScriptRoot $feedEntry)}}
foreach($n in $runtime.Keys){$rel='host64\'+$n;$dest=SafePath $root $rel;if(!(Test-Path -LiteralPath $dest) -or (Hash $dest) -ne (Hash $runtime[$n])){$changes[$rel]=@{Source=$runtime[$n]}}}
# Tested configuration (defaults\): used whole when the file is missing, never over an existing one.
$defaults=Join-Path $PSScriptRoot 'defaults'
$opti=ReadText (SafePath $root 'host64\OptiScaler.ini')
if(!$opti){$opti=ReadText (Join-Path $defaults 'OptiScaler.ini')}
$opti=SetIni $opti 'DLSS' 'ResetDlaaHistory' 'true';$opti=SetIni $opti 'DlssNr' 'Enabled' 'true'
$changes['host64\OptiScaler.ini']=@{Text=$opti}
# The helper writes a bare ReShade.ini (no [INPUT]) when it finds none; ship the tested one instead.
if(!(Test-Path -LiteralPath (SafePath $root 'host64\ReShade.ini'))){$changes['host64\ReShade.ini']=@{Text=(ReadText (Join-Path $defaults 'host64-ReShade.ini'))}}
# dlss5-feed.cfg: one key=value per line, CRLF-terminated, so a later hand edit or append cannot glue two keys.
# Forced keys are what the fixes need; every other tested key is added only if absent (host_window=1 keeps
# the helper window, where F6 opens OptiScaler, and Ctrl+F9 casts it into the game). The forced values are
# the 2026-10-02 played-on stack (Feeder 1.17.0): async home, work upscale and the 0.182 output hold.
$cfgLines=[Collections.Generic.List[string]]::new()
foreach($l in ((ReadText (SafePath $root 'dlss5-feed.cfg')) -split '\r?\n')){if($l.Trim()){$cfgLines.Add($l.Trim())}}
function CfgSet([string]$item,[bool]$force){$key=$item.Split('=')[0];for($i=0;$i -lt $cfgLines.Count;$i++){if($cfgLines[$i] -match ('^'+[regex]::Escape($key)+'=')){if($force){$cfgLines[$i]=$item};return}};$cfgLines.Add($item)}
foreach($item in @('enabled=1','mode=2','reset_every=0','async_home=1','hold_strength=0.182','mv_scale_x=1.000','mv_scale_y=1.000','work_resolution=100','work_upscale=1')){CfgSet $item $true}
foreach($l in ((ReadText (Join-Path $defaults 'dlss5-feed.cfg')) -split '\r?\n')){if($l.Trim()){CfgSet $l.Trim() $false}}
# Ctrl+F9 (show the helper window, and with it OptiScaler's menu, inside the game) is the documented way to
# reach the settings without Alt+Tab. cast_key=0 switches it off, which left users with no in-game route;
# an unbound key is bound to Ctrl+F9. Any other key the user chose is kept.
for($i=0;$i -lt $cfgLines.Count;$i++){if($cfgLines[$i] -match '^cast_key=0*\s*$'){$cfgLines[$i]='cast_key=120';CfgSet 'cast_mods=2' $true}}
$changes['dlss5-feed.cfg']=@{Text=(($cfgLines -join "`r`n")+"`r`n")}
$rs=ReadText (SafePath $root 'ReShade.ini')
if($rs){
    # Keep existing presets intact. The user selects our separate preset for the first run.
    # With an existing reshade-shaders\ as the effect root, only VORT (and the textures) are added from
    # ffxi-clarity-shaders\: adding its whole Shaders\** too would hand ReShade two DLSS5_Feed.fx.
    if($oldVort){$fxPath=$null}elseif($reuseShaders){$fxPath='.\ffxi-clarity-shaders\Shaders\vort_Shaders\**'}else{$fxPath='.\ffxi-clarity-shaders\Shaders\**'}
    if($rs -match '(?im)^EffectSearchPaths=(.*)$'){$paths=$Matches[1].Trim()}else{$paths=''}
    if($fxPath -and $paths -notlike '*ffxi-clarity-shaders*'){$rs=SetIni $rs 'GENERAL' 'EffectSearchPaths' ($paths+','+$fxPath).Trim(',')}
    if($rs -match '(?im)^TextureSearchPaths=(.*)$'){$paths=$Matches[1].Trim()}else{$paths=''}
    if($paths -notlike '*ffxi-clarity-shaders*'){$rs=SetIni $rs 'GENERAL' 'TextureSearchPaths' ($paths+',.\ffxi-clarity-shaders\Textures\**').Trim(',')}
    # FFXI's depth (dgVoodoo, Direct3D 8 projection) is not reversed; ReShade assumes reversed when nothing
    # says otherwise, which flips the feeder effect's depth tests and the orientation it reports to the host.
    # Decide it once where the user has not; an explicit RESHADE_DEPTH_INPUT_IS_REVERSED of any value is kept.
    if($rs -notmatch 'RESHADE_DEPTH_INPUT_IS_REVERSED='){
        if($rs -match '(?im)^PreprocessorDefinitions=(.*)$'){$defs=$Matches[1].Trim()}else{$defs=''}
        $rs=SetIni $rs 'GENERAL' 'PreprocessorDefinitions' ($defs+',RESHADE_DEPTH_INPUT_IS_REVERSED=0,RESHADE_DEPTH_INPUT_IS_UPSIDE_DOWN=0,RESHADE_DEPTH_INPUT_IS_LOGARITHMIC=0').Trim(',')
    }
}else{
    $rs="[GENERAL]`r`nEffectSearchPaths=.\ffxi-clarity-shaders\Shaders\**`r`nTextureSearchPaths=.\ffxi-clarity-shaders\Textures\**`r`nPresetPath=.\FFXI-Clarity.ini`r`nPreprocessorDefinitions=RESHADE_DEPTH_INPUT_IS_REVERSED=0,RESHADE_DEPTH_INPUT_IS_UPSIDE_DOWN=0,RESHADE_DEPTH_INPUT_IS_LOGARITHMIC=0,RESHADE_DEPTH_LINEARIZATION_FAR_PLANE=1000.0`r`n[INPUT]`r`nKeyOverlay=116,0,0,0`r`nKeyNextPreset=121,1,0,0`r`nKeyPreviousPreset=122,1,0,0`r`n[OVERLAY]`r`nAutoSavePreset=0`r`n[DEPTH]`r`nDepthCopyBeforeClears=0`r`n"
}
# Generic Depth: FFXI draws its 3D scene into a square buffer sized by the client's background
# resolution (registry 0003/0004). Lock the depth filter to it so the right buffer is picked on
# every launch. Applied when no filter exists yet, or when -DepthFilter is passed explicitly.
$depthIsFresh = $rs -notmatch '(?im)^FilterResolutionWidth='
if($win){
    # Windower's 3D buffer is window size x supersampling, not square: always lock the filter to it.
    $rs=SetIni $rs 'DEPTH' 'FilterResolutionWidth' "$($win.Profiles[0].BgW)"
    $rs=SetIni $rs 'DEPTH' 'FilterResolutionHeight' "$($win.Profiles[0].BgH)"
    $rs=SetIni $rs 'DEPTH' 'UseAspectRatioHeuristics' '4'
}elseif($retail -and $retail.BgW -and !$PSBoundParameters.ContainsKey('DepthFilter')){
    # Retail: the background resolution from the registry, which the FFXI Config tool rewrites (often not square).
    $rs=SetIni $rs 'DEPTH' 'FilterResolutionWidth' "$($retail.BgW)"
    $rs=SetIni $rs 'DEPTH' 'FilterResolutionHeight' "$($retail.BgH)"
    $rs=SetIni $rs 'DEPTH' 'UseAspectRatioHeuristics' '4'
}elseif($DepthFilter -gt 0 -and ($depthIsFresh -or $PSBoundParameters.ContainsKey('DepthFilter'))){
    $rs=SetIni $rs 'DEPTH' 'FilterResolutionWidth' "$DepthFilter"
    $rs=SetIni $rs 'DEPTH' 'FilterResolutionHeight' "$DepthFilter"
    $rs=SetIni $rs 'DEPTH' 'UseAspectRatioHeuristics' '4'
}
# ReShade keeps its first-run tutorial banner over the game until this is 4. A Windower main cannot
# dismiss it with F5 at all (its ReShade input hooks are off).
if($rs -notmatch '(?im)^TutorialProgress=4'){$rs=SetIni $rs 'OVERLAY' 'TutorialProgress' '4'}
$changes['ReShade.ini']=@{Text=$rs}
# Fills {0} {1} {2} in a launcher template in one pass, so a profile or folder named like a placeholder stays as typed.
# cmd reads a batch file in the console code page: a path or profile name beyond ASCII gets UTF-8 selected first.
function Fill-Launcher([string]$template,[string[]]$values){
    $text=[regex]::Replace($template,'\{([0-2])\}',[Text.RegularExpressions.MatchEvaluator]{param($m) $values[[int]$m.Groups[1].Value]})
    $text=$text -replace '\r?\n',"`r`n"
    if($text -match '[^\x00-\x7F]'){$text=$text -replace '^@echo off\r\n',"@echo off`r`nchcp 65001 >nul`r`n"}
    return ($text + "`r`n")
}
function New-OffLauncher([string]$exe,[string]$profile,[switch]$Ashita,[switch]$Program) {
    # Windower and Ashita-cli require elevation. Set the per-process overrides only on the far side of UAC.
    # Windower takes the profile as -p="name", Ashita-cli as the name of its boot file.
    if ($exe -match $cmdBadPath -or $profile -match $cmdBadName) {throw 'Invalid batch launcher path or profile.'}
    $template=@'
@echo off
setlocal DisableDelayedExpansion
set "CLARITY_ENTRY=%~f0"
set "CLARITY_STAGE=%~1"
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NonInteractive -Command "$ErrorActionPreference='Stop'; $id=[Security.Principal.WindowsIdentity]::GetCurrent(); if ([Security.Principal.WindowsPrincipal]::new($id).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {exit 0}; if ($env:CLARITY_STAGE -eq 'elevated') {exit 1}; Start-Process -FilePath $env:CLARITY_ENTRY -ArgumentList 'elevated' -Verb RunAs; exit 42"
if "%errorlevel%"=="42" exit /b 0
if not "%errorlevel%"=="0" goto noadmin
if not exist "%~dp0off\ReShade.ini" goto missing
if not exist "%~dp0off\Off.ini" goto missing
if not exist "%~dp0Run-ClarityOff.cmd" goto missing
if not exist "{0}" goto missing
"%~dp0Run-ClarityOff.cmd" "{0}" {1}
exit /b %errorlevel%
:missing
echo A file this start script needs is missing: {2}, or Clarity's own files in this folder.
echo Run Install.cmd again from the Clarity package to write the start scripts anew.
pause
exit /b 2
:noadmin
echo Nothing was started: this needs administrator rights, and the Windows question was not answered with Yes.
echo Start it again and choose Yes.
pause
exit /b 1
'@
    # A launcher that does not ask for administrator rights itself is started as it is: no administrator prompt is added.
    if($Program -and !(NeedsAdmin $exe)){$template=$template -replace '(?s)set "CLARITY_ENTRY=.*?if not "%errorlevel%"=="0" goto noadmin\r?\n',''}
    return (Fill-Launcher $template @($exe,$(if($Program){''}elseif($Ashita){"`"$profile.ini`""}else{"-p=`"$profile`""}),(Split-Path $exe -Leaf)))
}

# Windower main: a plain .cmd that starts the profile with ReShade's keyboard and mouse hooks off (stock ReShade's
# RESHADE_DISABLE_INPUT_HOOK). With the hooks on, ReShade sits in front of Windower's SetWindowsHookEx check, FFXI's own
# keyboard hook gets in, and Windower console text and binds leak into the game. Same elevation step as the off launcher.
function New-OnLauncher([string]$exe,[string]$profile) {
    if ($exe -match $cmdBadPath -or $profile -match $cmdBadName) {throw 'Invalid batch launcher path or profile.'}
    $template=@'
@echo off
rem Written by FFXI-DLSS5-Clarity Install.cmd: starts this Windower profile with Clarity on and Windower's key blocking intact.
setlocal DisableDelayedExpansion
set "CLARITY_ENTRY=%~f0"
set "CLARITY_STAGE=%~1"
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NonInteractive -Command "$ErrorActionPreference='Stop'; $id=[Security.Principal.WindowsIdentity]::GetCurrent(); if ([Security.Principal.WindowsPrincipal]::new($id).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {exit 0}; if ($env:CLARITY_STAGE -eq 'elevated') {exit 1}; Start-Process -FilePath $env:CLARITY_ENTRY -ArgumentList 'elevated' -Verb RunAs; exit 42"
if "%errorlevel%"=="42" exit /b 0
if not "%errorlevel%"=="0" goto noadmin
if not exist "{0}" goto missing
set "RESHADE_DISABLE_INPUT_HOOK=1"
start "" /D "{2}" "{0}" -p="{1}"
exit /b 0
:missing
echo Windower.exe was not found where this start script expects it.
echo Run Install.cmd again from the Clarity package to write the start scripts anew.
pause
exit /b 2
:noadmin
echo Nothing was started: this needs administrator rights, and the Windows question was not answered with Yes.
echo Start it again and choose Yes.
pause
exit /b 1
'@
    return (Fill-Launcher $template @($exe,$profile,(Split-Path $exe -Parent)))
}

foreach($e in $offPrograms){$changes["FFXI-Clarity-multibox\$(OffLauncherName (ProgramLabel $e))"]=@{Text=(New-OffLauncher $e '' -Program)}}
foreach($n in $ashitaOff){$changes["FFXI-Clarity-multibox\$(OffLauncherName $n)"]=@{Text=(New-OffLauncher (Join-Path $ashitaDir 'Ashita-cli.exe') $n -Ashita)}}
if($win){
    foreach($n in $win.Off){
        $exe=Join-Path $win.Dir 'Windower.exe'
        $changes["FFXI-Clarity-multibox\$(OffLauncherName $n)"]=@{Text=(New-OffLauncher $exe $n)}
    }
    foreach($pr in $onStart){
        $changes["FFXI-Clarity-multibox\$(OnLauncherName $pr.Name)"]=@{Text=(New-OnLauncher (Join-Path $win.Dir 'Windower.exe') "$($pr.Name)")}
    }
}
if($dgFixed){$changes['dgVoodoo.conf']=@{Text=$dgFixed}}
if(!$dg){$changes['dgVoodoo.conf']=@{Text="[General]`r`nOutputAPI=d3d11_fl11_0`r`nFullScreenMode=false`r`n[DirectX]`r`nVRAM=$setVram`r`nResolution=unforced`r`ndgVoodooWatermark=false`r`n"}}
# Retail: the same dgVoodoo and configuration beside FFXiMain.dll, where the game resolves d3d8.dll.
$gameChanges=@{}
if($retail){
    $gd=Join-Path $retail.Game 'd3d8.dll';$src=Join-Path $PSScriptRoot 'payload\d3d8.dll'
    if(!(Test-Path -LiteralPath $gd) -or (Hash $gd) -ne (Hash $src)){$gameChanges['d3d8.dll']=@{Source=$src}}
    $dgText=$(if($changes.ContainsKey('dgVoodoo.conf')){$changes['dgVoodoo.conf'].Text}else{$dg})
    if((ReadText (Join-Path $retail.Game 'dgVoodoo.conf')) -ne $dgText){$gameChanges['dgVoodoo.conf']=@{Text=$dgText}}
}
if($gameChanges.Count){
    # The game folder can be under Program Files while the loader folder is not: find out before anything is written.
    $probe=Join-Path $retail.Game ('FFXI-Clarity-write-test-'+[guid]::NewGuid().ToString('N'))
    try{[IO.File]::WriteAllText($probe,'');Remove-Item -LiteralPath $probe}
    catch{throw "Windows does not let this program write to $($retail.Game). Close it, right-click Install.cmd, choose Run as administrator and try again. No installation files changed."}
}
$backupDir=Join-Path $root ('FFXI-Clarity-backup-'+[guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($backupDir)
$records=[Collections.Generic.List[object]]::new()
foreach($rel in ($changes.Keys | Sort-Object)){$p=SafePath $root $rel;$before=$null;if(Test-Path -LiteralPath $p){$before=Hash $p;$saved=SafePath $backupDir $rel;[void][IO.Directory]::CreateDirectory((Split-Path $saved -Parent));Copy-Item -LiteralPath $p -Destination $saved};$records.Add([pscustomobject]@{Path=$rel;Before=$before;After=$null})}
# Game-folder files are kept under game\ in the backup and recorded with that folder, outside the receipt's Target.
$gameRecords=[Collections.Generic.List[object]]::new()
foreach($n in ($gameChanges.Keys | Sort-Object)){$p=Join-Path $retail.Game $n;$before=$null;if(Test-Path -LiteralPath $p){$before=Hash $p;$saved=SafePath $backupDir "game\$n";[void][IO.Directory]::CreateDirectory((Split-Path $saved -Parent));Copy-Item -LiteralPath $p -Destination $saved};$gameRecords.Add([pscustomobject]@{Path=$n;Before=$before;After=$null})}
$gameRecord=$(if($gameRecords.Count){[pscustomobject]@{Dir=$retail.Game;Files=$gameRecords}}else{$null})
# Windower's settings.xml lives outside the bootloader folder: kept whole in the backup, and recorded per element.
$winRecord=$null
if($win -and @($win.Profiles | Where-Object {$_.Set.Count}).Count){
    Copy-Item -LiteralPath $win.Settings -Destination (Join-Path $backupDir 'windower-settings.xml')
    $winRecord=[pscustomobject]@{Settings=$win.Settings;Profiles=@($win.Profiles | Where-Object {$_.Set.Count} | ForEach-Object {[pscustomobject]@{Name=$_.Name;Set=@($_.Set | ForEach-Object {[pscustomobject]$_})}})}
}
# VanaCore profiles are rewritten by the launcher, so only the one line is recorded; the whole file is kept in the backup.
$vanaRecord=$null
if($vanaLoad.Count){
    foreach($i in $vanaLoad){$p=Join-Path $vDir $i;if(Test-Path -LiteralPath $p){Copy-Item -LiteralPath $p -Destination (Join-Path $backupDir "vanacore-profile-$i")}}
    $vanaDone=[Collections.Generic.List[object]]::new();$vanaRecord=[pscustomobject]@{Dir=$vDir;Inis=$vanaDone}
}
try{
    foreach($i in $vanaLoad){$did=Set-VanaIgnore (Join-Path $vDir $i);$vanaDone.Add([pscustomobject]@{Name=$i;Mode=$did.Mode;Was=$did.Was;After=(Hash (Join-Path $vDir $i))})}
    foreach($r in $records){$p=SafePath $root $r.Path;$c=$changes[$r.Path];[void][IO.Directory]::CreateDirectory((Split-Path $p -Parent));if($c.ContainsKey('Source')){Copy-Item -LiteralPath $c.Source -Destination $p -Force;if((Hash $p) -ne (Hash $c.Source)){throw 'Copy verification failed.'}}else{WriteText $p $c.Text};$r.After=Hash $p}
    foreach($r in $gameRecords){$p=Join-Path $retail.Game $r.Path;$c=$gameChanges[$r.Path];if($c.ContainsKey('Source')){Copy-Item -LiteralPath $c.Source -Destination $p -Force;if((Hash $p) -ne (Hash $c.Source)){throw 'Copy verification failed.'}}else{WriteText $p $c.Text};$r.After=Hash $p}
    if($winRecord){
        foreach($pr in $win.Profiles){foreach($s in $pr.Set){$el=$pr.Node.SelectSingleNode($s.Element);if(!$el){$el=$pr.Node.AppendChild($winXml.Doc.CreateElement($s.Element))};$el.InnerText=$s.After}}
        WriteWindowerXml $win.Settings $winXml
    }
}catch{
    $failure=$_
    # The profile first and on its own, so a file that cannot be put back further down does not leave the line in it.
    foreach($i in $vanaLoad){try{$s=Join-Path $backupDir "vanacore-profile-$i";$p=Join-Path $vDir $i;if(Test-Path -LiteralPath $s){Copy-Item -LiteralPath $s -Destination $p -Force}elseif(Test-Path -LiteralPath $p){Remove-Item -LiteralPath $p -Force}}catch{}}
    $failedFiles=Join-Path $backupDir 'failed-install-files'
    foreach($r in $records){$p=SafePath $root $r.Path;if($r.Before){Copy-Item -LiteralPath (SafePath $backupDir $r.Path) -Destination $p -Force}elseif(Test-Path -LiteralPath $p){$dest=SafePath $failedFiles $r.Path;[void][IO.Directory]::CreateDirectory((Split-Path $dest -Parent));Move-Item -LiteralPath $p -Destination $dest}}
    foreach($r in $gameRecords){$p=Join-Path $retail.Game $r.Path;if($r.Before){Copy-Item -LiteralPath (SafePath $backupDir "game\$($r.Path)") -Destination $p -Force}elseif(Test-Path -LiteralPath $p){$dest=SafePath $failedFiles "game\$($r.Path)";[void][IO.Directory]::CreateDirectory((Split-Path $dest -Parent));Move-Item -LiteralPath $p -Destination $dest}}
    if($winRecord){Copy-Item -LiteralPath (Join-Path $backupDir 'windower-settings.xml') -Destination $win.Settings -Force}

    throw $failure
}finally{@{Target=$root;Files=@($records.ToArray());Game=$gameRecord;Windower=$winRecord;VanaCore=$vanaRecord;Version=$manifest.Version} | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Join-Path $backupDir 'receipt.json') -Encoding UTF8}
if($winRecord){Write-Output "Windower settings.xml updated (supersampling / bump mapping). Do not lower supersampling to 1 in the Windower launcher: that brings the blinking back."}
if($vanaRecord){Write-Output "VanaCore profile $($vanaLoad -join ', '): d3d8.ignore=0 set under [graphics], so the game loads dgVoodoo's d3d8.dll."}
Write-Output "Installed. Backup: $backupDir"
Write-Output 'Select FFXI-Clarity.ini in ReShade for the first check. Existing presets remain available. Run Test.cmd before launching FFXI.'
ReportLightingPack
