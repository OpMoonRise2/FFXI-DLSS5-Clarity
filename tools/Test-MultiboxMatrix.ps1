param([Parameter(Mandatory)][string]$Package)
$ErrorActionPreference='Stop'
$work=Join-Path $env:TEMP ('Clarity matrix '+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory $work
. "$Package\ClaritySetup.ps1" -TestOnly
$shell=New-Object -ComObject WScript.Shell
$admin=([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
function Require-Test($ok,$message){if(!$ok){throw $message}}
try{
    foreach($key in 'RESHADE_BASE_PATH_OVERRIDE','RESHADE_DISABLE_NETWORK_HOOK','RESHADE_DISABLE_INPUT_HOOK'){
        Require-Test (![Environment]::GetEnvironmentVariable($key)) "Unexpected inherited $key"
    }
    # An inert process records only its launch arguments and the three ReShade settings.
    @'
using System;
using System.Diagnostics;
using System.IO;
using System.Threading;
class Fixture {
    static void Main(string[] args) {
        var dir = AppDomain.CurrentDomain.BaseDirectory;
        var id = Process.GetCurrentProcess().Id.ToString();
        var lines = new [] { id, string.Join("|",args), Environment.CurrentDirectory,
            Environment.GetEnvironmentVariable("RESHADE_BASE_PATH_OVERRIDE") ?? "",
            Environment.GetEnvironmentVariable("RESHADE_DISABLE_NETWORK_HOOK") ?? "",
            Environment.GetEnvironmentVariable("RESHADE_DISABLE_INPUT_HOOK") ?? "" };
        File.WriteAllLines(Path.Combine(dir,id+".tmp"),lines);
        File.Move(Path.Combine(dir,id+".tmp"),Path.Combine(dir,id+".result"));
        for(int i=0;i<300 && !File.Exists(Path.Combine(dir,"done"));i++) Thread.Sleep(100);
    }
}
'@ | Set-Content "$work\Fixture.cs"
    & "$env:SystemRoot\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /target:winexe "/out:$work\Fixture.exe" "$work\Fixture.cs"
    if($LASTEXITCODE){throw 'Fixture compilation failed'}
    foreach($edition in 'Retail','Ashita','PhoenixXI','HorizonXI','VanaCore-script','Windower'){
        $dir=(New-Item -ItemType Directory "$work\$edition").FullName
        Copy-Item "$Package\payload\FFXI-Clarity-multibox" $dir -Recurse
        $off="$dir\FFXI-Clarity-multibox\off"
        Require-Test (!(Get-ChildItem $off -Recurse -File|Where-Object Extension -ne '.ini')) 'Unexpected OFF payload'
        $app=switch($edition){
            Retail {'pol.exe'}
            Windower {'Windower.exe'}
            'VanaCore-script' {'VanaCore-LSB.cmd'}
            default {'Ashita-cli.exe'}
        }
        if($app -like '*.cmd'){
            Copy-Item "$work\Fixture.exe" "$dir\Fixture.exe"
            '@"%~dp0Fixture.exe" --ini vanacore.demo.ini'|Set-Content "$dir\$app" -Encoding ASCII
        }else{Copy-Item "$work\Fixture.exe" "$dir\$app"}
        $expected=@()
        foreach($slot in 'Main','Alt One','Alt Two'){
            $disabled=$slot -ne 'Main'
            $pr=switch($edition){Retail {''};Windower {$slot};'VanaCore-script' {''};default {"$slot.ini"}}
            $file=New-GameLink $dir $dir "$dir\$app" $pr $disabled $slot
            $lnk=$shell.CreateShortcut($file)
            $arg=switch($edition){Windower {"-p=$slot"};'VanaCore-script' {'--ini|vanacore.demo.ini'};default {$pr}}
            $expected+=($arg+';'+$disabled)
            if($edition -eq 'Windower' -and !$admin){
                if($disabled){Require-Test ($lnk.Arguments -eq ('--off "'+"$dir\$app"+'" "'+$pr+'"')) 'Wrong Windower alt arguments'}
                else{Require-Test ($lnk.Arguments -eq '-p="Main"') 'Wrong Windower main arguments'}
                continue
            }
            $si=New-Object Diagnostics.ProcessStartInfo
            $si.FileName=$lnk.TargetPath
            $si.WorkingDirectory=$lnk.WorkingDirectory
            $si.Arguments=$lnk.Arguments
            $si.UseShellExecute=$app -like '*.cmd' -and !$disabled
            $si.WindowStyle='Hidden'
            if($edition -eq 'Windower' -and !$disabled){
                # Candidate only. Stock ReShade input opt-out, scoped to this one probe.
                $si.EnvironmentVariables['RESHADE_DISABLE_INPUT_HOOK']='1'
            }
            $null=[Diagnostics.Process]::Start($si)
        }
        if($edition -eq 'Windower' -and !$admin){'PASS Windower shortcut arguments only. UAC and child environment pending.';continue}
        $until=(Get-Date).AddSeconds(20)
        do{Start-Sleep -Milliseconds 200;$results=@(Get-ChildItem "$dir\*.result")}while($results.Count -lt 3 -and (Get-Date) -lt $until)
        Require-Test ($results.Count -eq 3) "$edition expected three running processes, saw $($results.Count)"
        $actual=foreach($item in $results){
            $r=[IO.File]::ReadAllLines($item.FullName)
            Require-Test (!!(Get-Process -Id $r[0] -ErrorAction SilentlyContinue)) 'No overlap'
            Require-Test ($r[2].TrimEnd('\') -eq $dir) "Incorrect working directory for $edition"
            $isOff=[bool]$r[3]
            if($isOff){Require-Test ($r[3] -eq $off -and $r[4] -eq '1' -and $r[5] -eq '1') "$edition OFF state"}
            else{Require-Test (!$r[4] -and $r[5] -eq $(if($edition -eq 'Windower'){'1'}else{''})) "$edition main state"}
            $r[1]+';'+$isOff
        }
        Require-Test (!(Compare-Object $expected $actual)) "$edition profile/override mix-up"
        [IO.File]::WriteAllText("$dir\done",'')
        "PASS $edition main + two simultaneous OFF processes, profile arguments and working directories"
    }
    foreach($offMode in $false,$true){
        $rejected=$false
        try{New-GameLink $work $work "$work\VanaCore.exe" 'vanacore.demo.ini' $offMode 'test'|Out-Null}
        catch{if($_.Exception.Message -notmatch 'cannot make a shortcut'){throw};$rejected=$true}
        Require-Test $rejected 'Direct VanaCore must remain launcher-managed'
    }
    'PASS VanaCore direct INI shortcuts refused for both modes'
}finally{
    $form.Dispose()
    foreach($folder in Get-ChildItem $work -Directory){[IO.File]::WriteAllText("$($folder.FullName)\done",'')}
    Start-Sleep -Seconds 1
    if((Resolve-Path -LiteralPath $work).Path -eq $work -and (Split-Path $work -Parent) -eq $env:TEMP.TrimEnd('\') -and (Split-Path $work -Leaf) -match '^Clarity matrix [a-f0-9]{32}$'){
        Remove-Item -LiteralPath $work -Recurse -Force
    }
}
