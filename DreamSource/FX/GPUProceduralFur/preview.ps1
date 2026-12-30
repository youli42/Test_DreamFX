param([string]$Engine = $env:UE_ENGINE_ROOT, [switch]$Capture, [switch]$NativeCapture)
$ErrorActionPreference = 'Stop'
$project = (Resolve-Path "$PSScriptRoot/../../../Test_DreamFX.uproject").Path
if (!$Engine) {
    $version = (Get-Content $project -Raw | ConvertFrom-Json).EngineAssociation
    $Engine = "$env:ProgramFiles/Epic Games/UE_$version"
}
$editor = (Resolve-Path "$Engine/Engine/Binaries/Win64/UnrealEditor.exe").Path
$options = @('/Game/GPUProceduralFur/Maps/L_GPUProceduralFurDemo','-nosplash','-NoSound','-NoLiveCoding','-FurPreview',
    '-ddc=InstalledNoZenLocalFallback',"-ExecutePythonScript=$PSScriptRoot/preview.py")
if ($NativeCapture) { $options += '-FurNativeCapture' }
if ($Capture -or $NativeCapture) { $options += @('-FurCapture','-RenderOffscreen','-unattended') }
& $editor $project @options
