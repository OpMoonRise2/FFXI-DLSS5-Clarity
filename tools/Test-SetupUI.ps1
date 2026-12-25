# Tests for installer\ClaritySetup.ps1: the window is built but never shown (-TestOnly), then driven through its own
# functions against throwaway folders. Nothing is installed anywhere real.
param([Parameter(Mandatory)][string]$Package, [Parameter(Mandatory)][string]$NvidiaDir)
$ErrorActionPreference = 'Stop'
function Assert($c, $m) { if (!$c) { throw "FAIL: $m" }; "PASS: $m" }
$root = Join-Path ([IO.Path]::GetTempPath()) ('fcu-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
try {
    # A game folder with the package inside it, the way a player extracts it.
    $game = Join-Path $root 'Ashita\bootloader'; [void][IO.Directory]::CreateDirectory("$game\host64")
    [IO.File]::WriteAllText("$game\xiloader.exe", 'x'); [IO.File]::WriteAllText("$root\Ashita\Ashita-cli.exe", 'x')
    Copy-Item "$NvidiaDir\*.dll" "$game\host64"
    [void][IO.Directory]::CreateDirectory("$root\Ashita\config\boot")
    [IO.File]::WriteAllLines("$root\Ashita\config\boot\main.ini", @('[ashita.boot]', 'file = .\bootloader\xiloader.exe', 'command = --server x'))
    [IO.File]::WriteAllLines("$root\Ashita\config\boot\example.ini", @('[ashita.boot]', 'file = .\bootloader\xiloader.exe'))
    [IO.File]::WriteAllLines("$root\Ashita\config\boot\gone.ini", @('[ashita.boot]', 'file = .\nowhere\loader.exe'))
    $pkg = Join-Path $game (Split-Path $Package -Leaf); Copy-Item $Package $pkg -Recurse
    . "$pkg\Files\ClaritySetup.ps1" -TestOnly
    Assert ($form -and $form.Controls.Count -gt 12 -and $banner.Controls.Count -eq 4) 'window builds with its banner artwork'
    Assert ((Find-Above 'Ashita-cli.exe') -eq "$root\Ashita") 'Ashita is found above the package folder'
    $ap = @(Get-AshitaProfiles "$root\Ashita")
    Assert ($ap.Count -eq 1 -and $ap[0].Name -eq 'main' -and $ap[0].Folder -eq $game) 'Ashita profiles: the working one, not example, not one whose loader is missing'
    Choose 'Ashita'
    Assert ($script:target -eq $game -and $folderBox.Text -eq $game -and ($form.ClientSize.Height -gt 700 -or $form.AutoScroll)) 'choosing Ashita selects the game folder and opens the details'
    Assert ((Get-SetupArgs) -join '|' -eq "-Target|$game") 'Ashita: only the target is passed to Setup.ps1'
    # Windower beside it: main + two alts on the same loader, one profile on another game.
    $w = Join-Path $root 'Windower'; [void][IO.Directory]::CreateDirectory("$w\other"); [IO.File]::WriteAllText("$w\Windower.exe", 'x'); [IO.File]::WriteAllText("$w\other\loader.exe", 'x')
    [IO.File]::WriteAllText("$w\settings.xml", "<?xml version=`"1.1`" encoding=`"utf-8`"?><settings><profile name=`"Main`"><executable>$game\xiloader.exe</executable></profile><profile name=`"Alt One`"><executable>$game\xiloader.exe</executable></profile><profile name=`"Else`"><executable>other\loader.exe</executable></profile><profile name=`"Broken`"><executable>C:\nowhere\x.exe</executable></profile></settings>")
    $wp = @(Get-WindowerProfiles $w)
    Assert ($wp.Count -eq 3 -and $wp[2].Folder -eq "$w\other" -and ($wp | ForEach-Object Name) -notcontains 'Broken') 'Windower profiles: game folder per profile, XML 1.1 header accepted, a missing loader left out'
    $script:kind = 'Windower'; $script:winDir = $w; $script:profiles = $wp
    Fill-Choice 'Main account (Clarity on)' @($wp | ForEach-Object { Show-Name $_.Name }) $null; Sync-Profiles
    Assert ($script:target -eq $game -and $off.Items.Count -eq 1 -and $off.Items[0] -eq 'Alt One') 'Windower: only profiles on the same game are offered as alts'
    $off.SetItemChecked(0, $true)
    Assert ((Get-SetupArgs) -join '|' -eq "-Target|$game|-Windower|$w|-OffProfile|Alt One|") 'Windower: target, Windower folder and the ticked alt are passed'
    # A real Check and Install through the window's own runner (the GPU check is skipped: fixtures have no card).
    $script:kind = 'Ashita'; $script:extra = @('-SkipGpuCheck'); $off.Items.Clear()
    $r = Invoke-Setup 'Check' (Get-SetupArgs)
    Assert (!$r.Failed -and ($r.Lines -match '^File prerequisites passed')) 'Check runs through the window and passes on the fixture'
    $r = Invoke-Setup 'Install' (Get-SetupArgs)
    Assert (($r.Lines -match '^Installed\. Backup: ') -and (Test-Path "$game\dxgi.dll")) 'Install runs through the window'
    $r = Invoke-Setup 'Check' @('-Target', "$root\nowhere")
    Assert ($r.Failed -and $r.Lines.Count -ge 1 -and !($r.Lines -match '^\s*\+ ')) 'a failure comes back as its message, without PowerShell position lines'
    $b = @(Get-ChildItem $game -Directory -Filter 'FFXI-Clarity-backup-*')[0].FullName
    $r = Invoke-Setup 'Restore' @('-Target', $game, '-Backup', $b)
    Assert (($r.Lines -match '^Restored original files') -and !(Test-Path "$game\dxgi.dll")) 'Restore runs through the window'
    Assert (!(Get-ChildItem ([Environment]::GetFolderPath('DesktopDirectory')) -Filter '*Clarity*.lnk' -ErrorAction SilentlyContinue | Where-Object { $_.CreationTime -gt (Get-Date).AddMinutes(-5) -and $_.Name -notlike 'Clarity test*' })) 'no desktop shortcut is created'
    # Undo after Install was run twice: both runs are undone, newest first, and only then it says "removed".
    $null = Invoke-Setup 'Install' (Get-SetupArgs); Add-Content "$game\dlss5-feed.cfg" "`r`nmine=1"; Start-Sleep -Milliseconds 1100
    $null = Invoke-Setup 'Install' (Get-SetupArgs)
    Assert (@(Get-OpenBackups).Count -eq 2 -and (Get-OpenBackups)[0].CreationTime -ge (Get-OpenBackups)[1].CreationTime) 'Undo sees both installation runs, newest first, and not the backup already restored'
    Run-Restore -NoQuestion
    Assert ($status.Text -eq 'Clarity uninstalled' -and !(Test-Path "$game\dxgi.dll") -and !(Test-Path "$game\host64\winmm.dll") -and !@(Get-OpenBackups).Count) 'Undo after two Install runs takes everything out'
    # Undo that cannot go through says so, and does not claim that Clarity is gone.
    $null = Invoke-Setup 'Install' (Get-SetupArgs); Add-Content "$game\dlss5-feed.addon32" 'changed'
    Run-Restore -NoQuestion
    Assert ($status.Text -eq 'Uninstall stopped' -and (Test-Path "$game\dxgi.dll")) 'Undo that is refused says that nothing was changed'
    # The real start: Clarity Setup.cmd is run, the window is shown, and its Ashita button is clicked.
    Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
    & "$env:SystemRoot\System32\cmd.exe" /c "`"$pkg\Clarity Setup.cmd`""
    $ui = $null; $names = @(); $AE = [Windows.Automation.AutomationElement]; $all = [Windows.Automation.Condition]::TrueCondition
    try {
        for ($i = 0; $i -lt 60 -and $names -notcontains 'VanaCore' -and $names -notcontains 'Continue'; $i++) {
            Start-Sleep -Milliseconds 500
            if (!$ui) { $ui = Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.CommandLine -like "*$pkg\Files\ClaritySetup.ps1*" } | Select-Object -First 1 }
            if ($ui) { $wins = @($AE::RootElement.FindAll('Children', [Windows.Automation.PropertyCondition]::new($AE::ProcessIdProperty, [int]$ui.ProcessId))); $names = @($wins | ForEach-Object { $_.FindAll('Descendants', $all) } | ForEach-Object { $_.Current.Name }) }
        }
        Start-Sleep -Seconds 1
        $wins = @($AE::RootElement.FindAll('Children', [Windows.Automation.PropertyCondition]::new($AE::ProcessIdProperty, [int]$ui.ProcessId)))
        $names = @($wins | ForEach-Object { $_.FindAll('Descendants', $all) } | ForEach-Object { $_.Current.Name })
        $win = $wins | Where-Object { $_.Current.Name -like 'Clarity*|  Final Fantasy XI*' } | Select-Object -First 1
        Assert ($win -and $names -contains 'Ashita' -and $names -contains 'HorizonXI' -and $names -contains 'VanaCore' -and $names -notcontains 'Continue') 'started from Clarity Setup.cmd the window opens with its buttons and no error box'
        $r = $win.Current.BoundingRectangle; $wa = [Windows.Forms.Screen]::PrimaryScreen.WorkingArea
        Assert ($r.Width -gt 400 -and $r.Left -ge $wa.Left -and $r.Top -ge $wa.Top -and $r.Right -le $wa.Right) 'the opened window is on the screen, not minimised'
        $btn = $win.FindFirst('Descendants', [Windows.Automation.PropertyCondition]::new($AE::NameProperty, 'Ashita'))
        $post = Add-Type -PassThru -Name Post -Namespace ClarityTest -MemberDefinition '[DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);'
        [void]$post::PostMessage([IntPtr]$btn.Current.NativeWindowHandle, 0xF5, [IntPtr]::Zero, [IntPtr]::Zero)
        # The game is found and the multiboxing question comes up before anything is checked or installed.
        $seen = '^(Check stopped|\d+ things? to fix first|Missing: .*)$|more than one account|already installed'
        for ($i = 0; $i -lt 60 -and !($names -match $seen); $i++) { Start-Sleep -Milliseconds 500; $names = @($AE::RootElement.FindAll('Children', [Windows.Automation.PropertyCondition]::new($AE::ProcessIdProperty, [int]$ui.ProcessId)) | ForEach-Object { $_.FindAll('Descendants', $all) } | ForEach-Object { $_.Current.Name }) }
        Assert (($names -match $seen) -and $names -notcontains 'Continue') 'a real click on Ashita finds the game and asks before installing'
    } finally { if ($ui) { Stop-Process -Id $ui.ProcessId -Force -ErrorAction SilentlyContinue } }
    # Ashita multiboxing through the window: a second game folder with a main and two alts on one loader.
    $a2 = Join-Path $root 'A2'; $g2 = "$a2\bootloader"; [void][IO.Directory]::CreateDirectory("$g2\host64"); [void][IO.Directory]::CreateDirectory("$a2\config\boot")
    [IO.File]::WriteAllText("$g2\xiloader.exe", 'x'); [IO.File]::WriteAllText("$a2\Ashita-cli.exe", 'x'); Copy-Item "$NvidiaDir\*.dll" "$g2\host64"
    foreach ($n in 'main', 'alt one', 'alt2') { [IO.File]::WriteAllLines("$a2\config\boot\$n.ini", @('[ashita.boot]', 'file = .\bootloader\xiloader.exe')) }
    $script:kind = 'Ashita'; $script:ashDir = $a2; $script:winDir = $null; $script:profiles = @(Get-AshitaProfiles $a2); $script:multibox = $true
    Fill-Choice 'Main account (Clarity on)' @($script:profiles | ForEach-Object Name) 'main'; Sync-Profiles
    Assert ($script:target -eq $g2 -and (@($off.Items) -join '|') -eq 'alt one|alt2' -and $off.Visible -eq $offLabel.Visible) 'Ashita: the other profiles on the same game are offered as alts'
    $off.SetItemChecked(0, $true); $script:extra = @('-SkipGpuCheck')
    Assert ((Get-SetupArgs) -join '|' -eq "-Target|$g2|-Ashita|$a2|-OffProfile|alt one||-SkipGpuCheck") 'Ashita: target, Ashita folder and the ticked alt are passed'
    $stale = "$g2\FFXI-Clarity-multibox\Start alt2 - Clarity off.cmd"; $off.SetItemChecked(1, $true); Run-Install -NoTest; $off.SetItemChecked(1, $false); Start-Sleep -Milliseconds 2500
    Assert (Test-Path -LiteralPath $stale) 'Ashita: two ticked alts get two start files'
    Run-Install -NoTest
    $start = "$g2\FFXI-Clarity-multibox\Start alt one - Clarity off.cmd"
    Assert ($status.Text -eq 'Clarity installed' -and (Test-Path -LiteralPath $start) -and (Get-Content -Raw -LiteralPath $start).Contains("`"$a2\Ashita-cli.exe`" `"alt one.ini`"") -and $bOpen.Text -eq 'Open start files' -and !(Test-Path -LiteralPath $stale)) 'installed again with one alt, the window writes that start file and takes the other alt''s old one out'
    $desk = Join-Path $root 'desk'; [void][IO.Directory]::CreateDirectory($desk); $made = @(Get-Shortcuts @(Get-StartFiles)); Add-DesktopIcons $made $desk
    $lnk = "$desk\FFXI alt one - Clarity off.lnk"
    $mainLnk = (New-Object -ComObject WScript.Shell).CreateShortcut("$desk\FFXI main - Clarity on.lnk")
    Assert ((Test-Path -LiteralPath $lnk) -and (New-Object -ComObject WScript.Shell).CreateShortcut($lnk).TargetPath -eq $start -and $made.Count -eq 2 -and $mainLnk.TargetPath -eq "$a2\Ashita-cli.exe" -and $mainLnk.Arguments -eq '"main.ini"') 'desktop shortcuts, when asked for: the main Ashita profile and the alt start file'
    Assert ($form.Text -like 'Clarity 1.4*' -and $bar.Value -eq 100 -and $linkLogs.Text -match 'logs') 'the window shows its version, a finished progress bar and the problem report link'
    [IO.File]::WriteAllText("$desk\FFXI mine.lnk", 'not ours'); Remove-DesktopIcons $desk
    Assert (!(Test-Path -LiteralPath $lnk) -and !(Test-Path -LiteralPath "$desk\FFXI main - Clarity on.lnk") -and (Test-Path -LiteralPath "$desk\FFXI mine.lnk")) 'Undo removes only the icons that start this game folder''s start files'
    Run-Restore -NoQuestion
    Assert ($status.Text -eq 'Clarity uninstalled' -and !(Test-Path -LiteralPath $start) -and $bOpen.Text -eq 'Open game folder') 'Undo takes the alt start file out again'
    # The two NVIDIA files: missing ones are named in plain words with where to get them; added ones let the check pass.
    $g3 = Join-Path $root 'A3\bootloader'; [void][IO.Directory]::CreateDirectory("$g3\host64"); [IO.File]::WriteAllText("$g3\xiloader.exe", 'x')
    $script:kind = 'Folder'; $script:ashDir = $null; $script:profiles = @(); $script:multibox = $false; $off.Items.Clear(); Use-Target $g3
    $okay = Show-Check (Invoke-Setup 'Check' (Get-SetupArgs))
    Assert (!$okay -and $status.Text -eq 'Missing: nvngx_dlss.dll and nvngx_dlssnr.dll' -and $detail.Text -match 'Add NVIDIA files' -and ($log.Lines -match 'RenoDX') -and ($log.Lines -match '^NEEDED: Supply Dependencies')) 'missing NVIDIA files are named, with where to get them and what to press'
    Copy-Nvidia @(Get-ChildItem "$NvidiaDir\*.dll" | ForEach-Object FullName)
    Assert ((Test-Path "$pkg\Files\Dependencies\nvngx_dlss.dll") -and (Test-Path "$pkg\Files\Dependencies\nvngx_dlssnr.dll") -and (Show-Check (Invoke-Setup 'Check' (Get-SetupArgs)))) 'added NVIDIA files go into Dependencies and the check then passes'
    # Launchers without account profiles: the launcher itself gets a Clarity-off start file.
    $pol = Join-Path $root 'POL'; [void][IO.Directory]::CreateDirectory($pol); [IO.File]::WriteAllText("$pol\pol.exe", 'no manifest')
    $pg = Join-Path $root 'PG'; [void][IO.Directory]::CreateDirectory("$pg\host64"); [IO.File]::WriteAllText("$pg\fixture.exe", 'x'); Copy-Item "$NvidiaDir\*.dll" "$pg\host64"
    $script:kind = 'Retail'; Use-Target $pol
    Assert ((Get-AltLauncher) -eq "$pol\pol.exe") 'Retail: the alt launcher is pol.exe in the game folder'
    $script:kind = 'Folder'; Use-Target $pg; $script:offProgram = "$pol\pol.exe"
    Assert ((Get-SetupArgs) -join '|' -eq "-Target|$pg|-OffProgram|$pol\pol.exe|-SkipGpuCheck") 'a launcher without profiles is passed as -OffProgram'
    Run-Install -NoTest
    $start = "$pg\FFXI-Clarity-multibox\Start PlayOnline - Clarity off.cmd"
    Assert ($status.Text -eq 'Clarity installed' -and (Test-Path -LiteralPath $start) -and (Get-Content -Raw -LiteralPath $start).Contains("`"%~dp0Run-ClarityOff.cmd`" `"$pol\pol.exe`"")) 'the launcher start file is written by Install'
    Run-Restore -NoQuestion; $script:offProgram = $null
    Assert ($status.Text -eq 'Clarity uninstalled' -and !(Test-Path -LiteralPath $start) -and $bRestore.Text -eq 'Uninstall') 'Uninstall takes it out again'
    # The window stays on the screen when it grows, and the Read me button hands Notepad one quoted path.
    $wa = [Drawing.Rectangle]::new(0, 0, 1920, 1040); $form.Top = $wa.Bottom - 200; Fit-Screen $wa
    Assert ($form.Bottom -le $wa.Bottom -and $form.Top -ge $wa.Top) 'the grown window is moved back onto the screen'
    $short = [Drawing.Rectangle]::new(0, 0, 1024, 720); Fit-Screen $short
    Assert ($form.AutoScroll -and $form.Height -eq 720 -and $form.Top -ge 0 -and $form.DisplayRectangle.Height -ge 748) 'on a short screen the window gets the height that fits and scrolls to its buttons'
    $form.ClientSize = $large; Fit-Screen $short; $wide = $form.Width; $form.ClientSize = $large; Fit-Screen $short
    Assert ($form.Height -eq 720 -and $form.Width -eq $wide) 'on a short screen it keeps that size when another choice is made'
    $src = Get-Content -Raw "$pkg\Files\ClaritySetup.ps1"
    Assert ($src.Contains('-ArgumentList "`"$(Join-Path') -and !$src.Contains('`\"') -and $src.Contains('Add_Shown({$form.WindowState=')) 'Read me passes one quoted path; the window is restored when shown'
    $form.Dispose()
    'All setup window tests passed.'
} finally { Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue }
