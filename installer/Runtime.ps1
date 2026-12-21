# Downloads are cached outside the release. Never execute candidates or extract an archive tree.
function Get-ClarityRuntime($name,$cache,$folders,[bool]$rtx50){
    $neural=$name -eq 'nvngx_dlssnr.dll'
    if(!$neural -and $name -ne 'nvngx_dlss.dll'){throw 'Unknown runtime.'}
    $expected=if(!$neural){'3975567B8943C53ACCE397F2B72380092F84F162D00B0D2C7D08A1025C563983'}elseif($rtx50){'E16BCF15E16E13F527491CDF7845B2FE6521A738D8F7C9C721866A8496E1FC8E'}else{'8270B350CD82DE5CE89806872CDD6B6A9249B80836B91BBEB3573470744CC206'}
    $dest=Join-Path $cache $name
    if([IO.File]::Exists($dest) -and (Get-FileHash -LiteralPath $dest).Hash -eq $expected){return}
    [void][IO.Directory]::CreateDirectory($cache)
    $part=Join-Path $cache ([guid]::NewGuid().ToString('N')+'.tmp')
    $zip="$part.zip"
    try{
        foreach($folder in $folders){
            $file=Join-Path $folder $name
            if([IO.File]::Exists($file) -and (Get-FileHash -LiteralPath $file).Hash -eq $expected){
                [IO.File]::Copy($file,$part);break
            }
        }
        if(![IO.File]::Exists($part)){

            $client=New-Object Net.WebClient
            $client.Headers['User-Agent']='ClaritySetup'
            try{
                [Net.ServicePointManager]::SecurityProtocol=[Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
                if(!$neural){
                    $client.DownloadFile('https://raw.githubusercontent.com/NVIDIA/DLSS/v310.9.1/lib/Windows_x86_64/rel/nvngx_dlss.dll',$part)
                }elseif(!$rtx50){
                    $client.DownloadFile('https://media.githubusercontent.com/media/HECer/ComfyUI-DLSS5/45d433363a94071227e1e8bf4ddee0bc6f5ed3dd/runtime/nvngx_dlssnr.dll',$part)
                }else{
                    $client.DownloadFile('https://github.com/RankFTW/rhi-repo/releases/download/dlssnr-310.8.0/nvngx_dlssnr_310.8.0.zip',$zip)
                    if((Get-FileHash -LiteralPath $zip).Hash -ne '388C0A7912E15EC911B9C9E11A692142B11FE387DDF2B637D8C358138FFFB3AC'){throw 'The neural download changed. Installation stopped.'}
                    Add-Type -AssemblyName System.IO.Compression.FileSystem
                    $archive=[IO.Compression.ZipFile]::OpenRead($zip)
                    try{[IO.Compression.ZipFileExtensions]::ExtractToFile($archive.GetEntry($name),$part)}finally{$archive.Dispose()}
                }
            }finally{$client.Dispose()}
        }
        if((Get-FileHash -LiteralPath $part).Hash -ne $expected){throw 'Runtime verification failed. Installation stopped.'}
        if([IO.File]::Exists($dest)){[IO.File]::Replace($part,$dest,"$part.previous")}else{[IO.File]::Move($part,$dest)}
    }finally{
        foreach($tmp in $part,$zip){if([IO.File]::Exists($tmp)){[IO.File]::Delete($tmp)}}
    }
}

