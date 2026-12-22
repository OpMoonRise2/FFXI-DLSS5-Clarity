param([string]$AutoTest)
$ErrorActionPreference='Stop'
$pkg=Join-Path $PSScriptRoot '..\dist\FFXI-DLSS5-Clarity-1.3.6-rc5-TEST-ONLY'
$pkg=(Resolve-Path $pkg).Path
. "$pkg\ClaritySetup.ps1" -TestOnly
$fixture=Join-Path $env:TEMP ('ClarityRetailTest-'+[guid]::NewGuid().ToString('N'))
$polTest=Join-Path $fixture 'PlayOnlineViewer'
$gameTest=Join-Path $fixture 'FINAL FANTASY XI'
function Get-ItemProperty {
    param($Path,$ErrorAction)
    if($Path -like '*\InstallFolder'){[pscustomobject]@{'1000'=$polTest;'0001'=$gameTest}}
    elseif($Path -like '*\FinalFantasyXI'){[pscustomobject]@{'0001'=1920;'0002'=1080;'0003'=3072;'0004'=1728}}
}
try{
    $null=New-Item -ItemType Directory -Path $polTest,$gameTest
    [IO.File]::WriteAllText("$polTest\pol.exe",'')
    [IO.File]::WriteAllText("$gameTest\FFXiMain.dll",'')
    $script:catalog=@()
    Select-Client "$polTest\pol.exe" ''
    if($game.Text -ne "$polTest\pol.exe"){throw 'Test profile mismatch'}
    $form.Text='Clarity | Retail test only'
    $script:makeDialog=${function:New-RuntimeDialog}
    function New-RuntimeDialog {
        $dialog=& $script:makeDialog @args
        $dialog.Text='Clarity | Add NVIDIA files - RC5'
        return $dialog
    }
    if($AutoTest){
        $timer=New-Object Windows.Forms.Timer
        $timer.Interval=350
        $timer.Add_Tick({
            $timer.Stop()
            $dlg=[Windows.Forms.Application]::OpenForms|Where-Object Text -eq 'Clarity | Add NVIDIA files - RC5'|Select-Object -First 1
            try{
                if(!$dlg){throw 'Missing DLL dialog'}
                $data=New-Object Windows.Forms.DataObject
                $data.SetData([Windows.Forms.DataFormats]::FileDrop,[string[]][IO.Directory]::GetFiles($AutoTest,'*.dll'))
                $evt=[Windows.Forms.DragEventArgs]::new($data,0,0,0,1,0)
                $null=[Windows.Forms.Control].GetMethod('OnDragDrop',[Reflection.BindingFlags]'Instance,NonPublic').Invoke($dlg.Controls['Drop'],@($evt))
                if(!$dlg.Controls['Finish'].Enabled){
                    $script:failure=$dlg.Controls['Status'].Text+' '+($Error|Select-Object -First 3|ForEach-Object {$_.Exception.Message})
                }else{$dlg.Controls['Finish'].PerformClick()}
            }catch{$script:failure=$_.Exception.Message}
            finally{if($dlg -and $dlg.Visible){$dlg.Close()}}
        })
        $timer.Start()
    }
    Run-Setup Install -Quick
    if($AutoTest -and $summary.Text -ne 'Clarity is installed'){throw "Test failed $script:failure $($log.Text)"}
    if($summary.Text -eq 'Clarity is installed'){
        foreach($dll in 'nvngx_dlss.dll','nvngx_dlssnr.dll'){
            if(!(Test-Path -LiteralPath "$polTest\host64\$dll")){throw "Missing $dll in test installation"}
        }
        if($AutoTest){'PASS Retail modal drop and installation';return}
        [void][Windows.Forms.MessageBox]::Show("Both DLLs verified and installed in the temporary Retail profile. Your game was untouched. Close this message to discard the test.",'Clarity | Retail test passed')
    }elseif($summary.Text -ne 'Install canceled'){throw $log.Text}
}catch{if($AutoTest){throw};[void][Windows.Forms.MessageBox]::Show($_.Exception.Message,'Clarity | Retail test stopped')}
finally{
    $form.Dispose()
    if((Test-Path -LiteralPath $fixture) -and (Resolve-Path -LiteralPath $fixture).Path -eq $fixture -and (Split-Path $fixture -Parent) -eq $env:TEMP.TrimEnd('\') -and (Split-Path $fixture -Leaf) -match '^ClarityRetailTest-[a-f0-9]{32}$'){
        Remove-Item -LiteralPath $fixture -Recurse -Force
    }
}
