# Desktop shortcuts, made by Clarity Setup and by Install.cmd.
function New-GameLink($folder,$root,$file,$profile,$disabled,$label,[switch]$NoReplace,[switch]$WindowerMain){
    $name=[IO.Path]::GetFileNameWithoutExtension($file)
    if($name -eq 'VanaCore' -and $profile){throw 'VanaCore profiles start from your launcher (for example the CatsEyeXI launcher), which logs in for them. Setup cannot make a shortcut for one.'}
    $mode=if($disabled){'OFF'}elseif($WindowerMain){'Windower'}else{'ON'}
    $link=Join-Path $folder (("Clarity $label - $name - $mode" -replace '[\\/:*?"<>|]','_')+'.lnk')
    
    if($NoReplace){$link=Join-Path $folder (("Clarity $label - $mode" -replace '[\\/:*?"<>|]','_')+'.lnk')}
    if($WindowerMain){$link=Join-Path $folder (("Clarity $label - Windower" -replace '[\\/:*?"<>|]','_')+'.lnk')}
    $obj=(New-Object -ComObject WScript.Shell).CreateShortcut($link)
    if(Test-Path -LiteralPath $link){
        if($NoReplace){throw "A shortcut already has this name. Choose another name."}
        if($obj.Description -notlike "Clarity $mode *" -or $obj.WorkingDirectory -ne (Split-Path $file)){throw "Existing shortcut belongs to another setup. Choose a different set name. $link"}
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
