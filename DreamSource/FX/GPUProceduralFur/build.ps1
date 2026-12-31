# 在项目现有内容之外单独重建，单文件 DFX 构建需要先生成依赖模块。
param([string]$Engine = $env:UE_ENGINE_ROOT, [switch]$IsolatedShaders)
$ErrorActionPreference = 'Stop'
$project = (Resolve-Path "$PSScriptRoot/../../../Test_DreamFX.uproject").Path
if (!$Engine) {
    $version = (Get-Content $project -Raw | ConvertFrom-Json).EngineAssociation
    $Engine = "$env:ProgramFiles/Epic Games/UE_$version"
}
$editor = (Resolve-Path "$Engine/Engine/Binaries/Win64/UnrealEditor-Cmd.exe").Path
function Invoke-FurCommandlet {
    & $editor $project -unattended -nopause -nosplash -nullrhi -ddc=InstalledNoZenLocalFallback @args
    if ($LASTEXITCODE) { throw "UE commandlet failed ($LASTEXITCODE) $args" }
}
Invoke-FurCommandlet -run=pythonscript "-script=$PSScriptRoot/build_patch.py"
Invoke-FurCommandlet -run=pythonscript "-script=$PSScriptRoot/import_fox.py"
$shaderRoot = (Resolve-Path "$PSScriptRoot/../../Shader").Path
$materials = foreach ($name in 'M_FoxMoonPool','M_FoxNight','M_FoxEyes','M_FurUndercoat','M_FurRibbon') {
    (Resolve-Path "$shaderRoot/GPUProceduralFur/Material/$name.dss").Path
}
if ($IsolatedShaders) {
    # 仅打包副本使用 -All。check -Shaders 同时生成并保存资产。
    $files = Get-ChildItem $shaderRoot -Recurse -File -Include *.dss,*.dsi,*.dsp,*.dsm,*.dsf
    if ($files | Where-Object { $_.FullName -notin $materials }) {
        throw "Expected an isolated GPUProceduralFur shader directory: $shaderRoot"
    }
    Invoke-FurCommandlet -run=DreamShader check -All -Shaders -Platform=SM6 -Force
} else {
    foreach ($source in $materials) {
        Invoke-FurCommandlet -run=DreamShader check "-Source=$source"
        Invoke-FurCommandlet -run=DreamShader compile "-Source=$source" -Force -CleanNew
        Invoke-FurCommandlet -run=DreamShader check "-Source=$source" -Shaders -Platform=SM6
    }
}
foreach ($file in 'NM/FurSeed.dfm','NM/FurBend.dfm','NS_GPUProceduralFur.dfs') {
    Invoke-FurCommandlet -run=DreamFX "-File=$PSScriptRoot/Niagara/$file" -Force
}
Invoke-FurCommandlet -run=DreamFX "-File=$PSScriptRoot/Niagara/NS_GPUProceduralFur.dfs" -Verify
Invoke-FurCommandlet -run=DreamUICompileWidgets "-Manifest=DreamSource/UI/GPUProceduralFur/widgets.json"
