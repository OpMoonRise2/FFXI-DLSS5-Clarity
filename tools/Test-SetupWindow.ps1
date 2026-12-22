# Starts the unsigned Clarity Setup.exe the way a player does and checks which windows open.
# Setup's own window must appear with no console behind it, and a script failure must still be shown.
param([Parameter(Mandatory)][string]$Package)
$ErrorActionPreference='Stop'
function Assert($ok,$name){if(!$ok){throw "FAIL: $name"};Write-Output "PASS: $name"}
Add-Type @'
using System;using System.Collections.Generic;using System.Runtime.InteropServices;using System.Text;
public static class Win{
 delegate bool CB(IntPtr h,IntPtr p);
 [DllImport("user32.dll")] static extern bool EnumWindows(CB c,IntPtr p);
 [DllImport("user32.dll")] static extern bool EnumChildWindows(IntPtr h,CB c,IntPtr p);
 [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
 [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern int GetClassName(IntPtr h,StringBuilder s,int n);
 [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern int GetWindowText(IntPtr h,StringBuilder s,int n);
 [DllImport("user32.dll")] static extern bool PostMessage(IntPtr h,uint m,IntPtr w,IntPtr l);
 static string Text(IntPtr h){var s=new StringBuilder(4096);GetWindowText(h,s,4096);return s.ToString();}
 public static int Consoles(){int n=0;EnumWindows((h,p)=>{var s=new StringBuilder(256);GetClassName(h,s,256);
  if(IsWindowVisible(h)&&(s.ToString()=="ConsoleWindowClass"||s.ToString()=="CASCADIA_HOSTING_WINDOW_CLASS"))n++;return true;},IntPtr.Zero);return n;}
 public static IntPtr Find(string title){IntPtr r=IntPtr.Zero;EnumWindows((h,p)=>{if(IsWindowVisible(h)&&Text(h)==title){r=h;return false;}return true;},IntPtr.Zero);return r;}
 public static string Body(IntPtr w){var a=new List<string>();EnumChildWindows(w,(h,p)=>{a.Add(Text(h));return true;},IntPtr.Zero);return string.Join("\n",a);}
 public static void Close(IntPtr h){PostMessage(h,0x10,IntPtr.Zero,IntPtr.Zero);}
}
'@
function Wait-Window($title){for($i=0;$i -lt 120;$i++){$h=[Win]::Find($title);if($h -ne [IntPtr]::Zero){return $h};Start-Sleep -Milliseconds 500};throw "FAIL: no window titled '$title'"}
$before=[Win]::Consoles()
# Control: a normal console program must be seen by the check, or the check proves nothing.
$c=Start-Process "$env:SystemRoot\System32\cmd.exe" '/k' -PassThru
for($i=0;$i -lt 20 -and [Win]::Consoles() -le $before;$i++){Start-Sleep -Milliseconds 500}
Assert ([Win]::Consoles() -gt $before) 'control: a console window is detected'
Stop-Process -Id $c.Id
for($i=0;$i -lt 20 -and [Win]::Consoles() -gt $before;$i++){Start-Sleep -Milliseconds 500}
$exe=Join-Path $Package 'Clarity Setup.exe'
$p=Start-Process $exe -PassThru
$h=Wait-Window 'Clarity  |  Final Fantasy XI'
Start-Sleep 2
Assert ([Win]::Consoles() -le $before) 'Setup window opens with no console window'
[Win]::Close($h)
Assert ($p.WaitForExit(30000)) 'Setup exits when its window closes'
Assert ([Win]::Find('Clarity') -eq [IntPtr]::Zero) 'closing Setup shows no error'
# A script that fails to start must say why, now that no console shows it.
$ui=Join-Path $Package 'ClaritySetup.ps1'
$saved=[IO.File]::ReadAllBytes($ui)
try{
    [IO.File]::WriteAllText($ui,"throw 'clarity-test-failure'")
    $p=Start-Process $exe -PassThru
    $h=Wait-Window 'Clarity'
    Assert ([Win]::Body($h) -match 'clarity-test-failure') 'a failed script shows its error text'
    Assert ([Win]::Consoles() -le $before) 'a failed script opens no console window'
    [Win]::Close($h)
    [void]$p.WaitForExit(30000)
}finally{[IO.File]::WriteAllBytes($ui,$saved)}
