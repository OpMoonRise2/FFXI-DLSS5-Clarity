# Desktop shortcuts, made by Clarity Setup and by Install.cmd.
# A VanaCore profile only runs from the launcher that made it, so it can't have a shortcut. A start script can.
function Test-LauncherOnly($file,$profile){[IO.Path]::GetFileNameWithoutExtension($file) -eq 'VanaCore' -and [bool]$profile}
function New-GameLink($folder,$root,$file,$profile,$disabled,$label,[switch]$NoReplace,[switch]$WindowerMain){
    $name=[IO.Path]::GetFileNameWithoutExtension($file)
    if(Test-LauncherOnly $file $profile){throw 'VanaCore profiles have to start from their own launcher (for example the CatsEyeXI launcher), so Setup can''t make a shortcut for them.'}
    $mode=if($disabled){'OFF'}else{'ON'}
    $link=Join-Path $folder (("Clarity $label - $name - $mode" -replace '[\\/:*?"<>|]','_')+'.lnk')
    
    if($NoReplace){$link=Join-Path $folder (("Clarity $label - $mode" -replace '[\\/:*?"<>|]','_')+'.lnk')}
    $shell=New-Object -ComObject WScript.Shell
    if($WindowerMain){
        # Same short name as every other shortcut, unless another launcher's main already has it.
        $short=Join-Path $folder (("Clarity $label - ON" -replace '[\\/:*?"<>|]','_')+'.lnk')
        if(!(Test-Path -LiteralPath $short) -or $shell.CreateShortcut($short).WorkingDirectory -eq (Split-Path $file)){$link=$short}
    }
    $obj=$shell.CreateShortcut($link)
    if(Test-Path -LiteralPath $link){
        if($NoReplace){throw "You already have a shortcut with this name. Pick another name."}
        if($obj.Description -notlike "Clarity $mode *" -or $obj.WorkingDirectory -ne (Split-Path $file)){throw "You already have a shortcut with this name for a different game. Rename or delete it, then try again: $link"}
        $obj.Arguments=''
    }
    $obj.WorkingDirectory=Split-Path $file
    $obj.IconLocation="$file,0"
    if($disabled -or $WindowerMain){
        $obj.TargetPath="$root\FFXI-Clarity-multibox\ClarityOff.exe"
        $obj.Arguments=$(if($WindowerMain){'--main'}else{'--off'})+' "'+$file+'" "'+$profile+'"'
    }else{
        $obj.TargetPath=$file
        if($profile){$obj.Arguments=$(if($name -eq 'Windower'){'-p='}else{''})+'"'+$profile+'"'}
    }
    $obj.Description="Clarity $mode  $profile"
    $obj.Save()
    if($WindowerMain){
        # 1.3.6 named this shortcut "- Windower". Take that one away once its replacement exists.
        $old=Join-Path $folder (("Clarity $label - Windower" -replace '[\\/:*?"<>|]','_')+'.lnk')
        if(Test-Path -LiteralPath $old){
            $was=$shell.CreateShortcut($old)
            if($was.Description -like 'Clarity Windower *' -and $was.TargetPath -eq $obj.TargetPath -and $was.Arguments -eq $obj.Arguments){Remove-Item -LiteralPath $old}
        }
    }
    $link
}
# Install.cmd on Windower: the same shortcuts Clarity Setup makes. The main needs its own one: started any other way,
# Windower's console text and key binds reach the game again. Never stops an install that has already finished.
function Add-WindowerLinks($folder,$root,$windowerExe,[string[]]$mains,[string[]]$offs){
    foreach($p in $mains){
        $title=if($p){$p}else{'Default'}
        try{$link=New-GameLink $folder $root $windowerExe $p $false $title -WindowerMain
            "Start your main with `"$([IO.Path]::GetFileNameWithoutExtension($link))`" on your desktop, every time."
        }catch{"WARNING: no desktop shortcut for '$title': $($_.Exception.Message)"}
    }
    foreach($p in $offs){
        $link=Join-Path $folder ((("Clarity $p - OFF") -replace '[\\/:*?"<>|]','_')+'.lnk')
        try{if(!(Test-Path -LiteralPath $link)){$link=New-GameLink $folder $root $windowerExe $p $true $p -NoReplace}
            "Start every extra account with `"$([IO.Path]::GetFileNameWithoutExtension($link))`" on your desktop."
        }catch{"WARNING: no desktop shortcut for '$p': $($_.Exception.Message)"}
    }
}
