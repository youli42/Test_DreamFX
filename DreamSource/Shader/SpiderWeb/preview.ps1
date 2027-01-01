#Requires -Version 7.0
param([string]$Engine = $env:UE_ENGINE_ROOT, [switch]$Build, [switch]$Capture)
$ErrorActionPreference = 'Stop'
$project = (Resolve-Path "$PSScriptRoot/../../../Test_DreamFX.uproject").Path
$root = Split-Path $project
if (!$Engine) {
    $version = (Get-Content $project -Raw | ConvertFrom-Json).EngineAssociation
    $Engine = "$env:ProgramFiles/Epic Games/UE_$version"
}
$bin = "$Engine/Engine/Binaries/Win64"
if ($Build) {
    & "$Engine/Engine/Build/BatchFiles/Build.bat" Test_DreamFXEditor Win64 Development "-Project=$project" -WaitMutex -NoHotReloadFromIDE
    if ($LASTEXITCODE) { throw "Test_DreamFXEditor build failed" }
}
foreach ($file in 'M_WebDecal.dss','M_WebFusion.dss','M_WebStage.dss','MI_WebGallery.dsi') {
    $source = Get-Item "$PSScriptRoot/Material/$file"
    $name = $source.BaseName
    $asset = Get-Item "$root/Content/SpiderWeb/Material/$name.uasset" -ErrorAction SilentlyContinue
    if (!$Build -and $asset -and $asset.LastWriteTimeUtc -ge $source.LastWriteTimeUtc) { continue }
    # check -Shaders generates and saves the material as part of checking the HLSL.
    & "$bin/UnrealEditor-Cmd.exe" $project -run=DreamShader check "-Source=$($source.FullName)" -Force -Shaders -Platform=SM6 -nullrhi -nosplash -nopause -unattended -ddc=InstalledNoZenLocalFallback
    if ($LASTEXITCODE) { throw "DreamShader check failed for $name" }
}
$guide = Get-Item "$root/Content/SpiderWeb/UI/WBP_WebGuide.uasset" -ErrorAction SilentlyContinue
$uiRoot = "$root/DreamSource/UI/SpiderWeb"
if ($Build -or !$guide -or (Get-ChildItem $uiRoot -File | Where-Object LastWriteTimeUtc -gt $guide.LastWriteTimeUtc)) {
    & "$bin/UnrealEditor-Cmd.exe" $project -run=DreamUICompileWidgets "-Manifest=DreamSource/UI/SpiderWeb/widgets.json" -nullrhi -unattended -nopause -nosplash -ddc=InstalledNoZenLocalFallback
    if ($LASTEXITCODE) { throw 'DreamGUI guide build failed' }
}
$options = @($project, '/Game/SpiderWeb/Maps/L_SpiderWebDemo',
    '-game','-windowed','-nosplash','-NoSound','-NoLiveCoding','-ddc=InstalledNoZenLocalFallback',
    '-ExecCmds=DisableAllScreenMessages','-log=WebPreview.log')
if ($Capture) {
    $output = "$root/Saved/WebGallery"
    New-Item -ItemType Directory -Force $output | Out-Null
    $start = [DateTime]::UtcNow
    & "$bin/UnrealEditor-Cmd.exe" @options -WebCapture -RenderOffscreen -ForceRes -unattended -UseFixedTimeStep -FPS=30 -ResX=1920 -ResY=1080
    if ($LASTEXITCODE) { throw 'Web preview failed. See Saved/Logs/WebPreview.log' }
    foreach ($i in 0..419) {
        $frame = Get-Item (Join-Path $output ('Web{0:d4}.png' -f $i)) -ErrorAction SilentlyContinue
        if (!$frame -or !$frame.Length -or $frame.LastWriteTimeUtc -lt $start) {
            throw "Missing or stale frame $i. See Saved/Logs/WebPreview.log"
        }
    }
    if (Get-Command ffmpeg -ErrorAction SilentlyContinue) {
        & ffmpeg -loglevel error -y -framerate 30 -i "$output/Web%04d.png" -frames:v 420 -c:v libx264 -crf 16 -pix_fmt yuv420p -movflags +faststart "$output/SpiderWebGallery.mp4"
        if ($LASTEXITCODE) { throw 'ffmpeg failed' }
    }
    Write-Output $output
} else {
    & "$bin/UnrealEditor.exe" @options -ResX=1600 -ResY=900
}
