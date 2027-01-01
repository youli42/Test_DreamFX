#requires -Version 7.0
param([string]$Engine = $env:UE_ENGINE_ROOT, [switch]$Lite)
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false # robocopy 0..7 都是成功
$root = (Resolve-Path "$PSScriptRoot/../../..").Path
$base = Join-Path $root 'Saved/FurPackage'
$work = Join-Path $base 'Project'
$project = Join-Path $work 'Test_DreamFX.uproject'
$map = '/Game/GPUProceduralFur/Maps/L_GPUProceduralFurDemo'
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
if ($Lite) { $stamp += '-Lite' }
$out = Join-Path $base "Output/$stamp"

# 仅镜像固定的临时输入目录，保留 UE 编译缓存。插件根目录可以是联接点。
function Sync-FurInput([string]$Relative) {
    $src = (Resolve-Path "$root/$Relative").Path
    $dst = [IO.Path]::GetFullPath("$work/$Relative")
    if (!$dst.StartsWith("$work\", [StringComparison]::OrdinalIgnoreCase)) { throw "Unsafe path: $dst" }
    for ($dir = $dst; $dir -ne $root; $dir = Split-Path $dir) {
        if ((Test-Path -LiteralPath $dir) -and (Get-Item -Force -LiteralPath $dir).LinkType) {
            throw "Refusing to mirror into a link: $dir"
        }
    }
    & robocopy.exe $src $dst /MIR /XJ /R:1 /W:1 /NFL /NDL /NJH /NJS /NP /XD .git Binaries Intermediate __pycache__ /XF .git
    if ($LASTEXITCODE -ge 8) { throw "robocopy failed ($LASTEXITCODE): $Relative" }
}

function Invoke-FurPackaging {
    if (!$Engine) {
        $version = (Get-Content "$root/Test_DreamFX.uproject" -Raw | ConvertFrom-Json).EngineAssociation
        $Engine = "$env:ProgramFiles/Epic Games/UE_$version"
    }
    $batch = (Resolve-Path "$Engine/Engine/Build/BatchFiles").Path
    Write-Host '[1/5] Sync saved inputs'
    foreach ($name in 'DreamFX','DreamShader','DreamGUI','UE_MCP_Bridge') {
        if (!(Test-Path "$root/Plugins/$name/$name.uplugin")) { throw "Missing plugin: $name. Check git submodules." }
        Sync-FurInput "Plugins/$name"
    }
    foreach ($path in 'Config','Source','DreamSource/FX/GPUProceduralFur','DreamSource/Shader/GPUProceduralFur',
                       'DreamSource/UI/GPUProceduralFur','RawContent/GPUProceduralFur','Content/GPUProceduralFur/Maps') {
        Sync-FurInput $path
    }
    Copy-Item "$root/Test_DreamFX.uproject" $project -Force
    $ini = "$work/Config/DefaultEngine.ini"
    $settings = Get-Content $ini -Raw
    if ($settings -notmatch '(?m)^GameDefaultMap=') { throw 'Missing GameDefaultMap in DefaultEngine.ini' }
    ($settings -replace '(?m)^GameDefaultMap=[^\r\n]*',"GameDefaultMap=$map") | Set-Content $ini -NoNewline
    Add-Content "$work/Config/DefaultGame.ini" @"

[/Script/UnrealEd.ProjectPackagingSettings]
!DirectoriesToAlwaysCook=ClearArray
+DirectoriesToAlwaysCook=(Path="/Game/GPUProceduralFur")
bUseZenStore=False
"@

    if ($Lite) {
        # 仅调整打包副本。保留实时光追、Lumen、虚拟阴影和 Niagara。
        Write-Host 'Lite: DX12 / SM6, no path tracer or neural denoiser'
        $descriptor = Get-Content $project -Raw | ConvertFrom-Json
        $descriptor.Plugins = @($descriptor.Plugins | Where-Object Name -ne 'NNEDenoiser')
        $descriptor.Plugins += @{ Name = 'NNEDenoiser'; Enabled = $false }
        $descriptor | ConvertTo-Json -Depth 32 | Set-Content $project
        Add-Content $ini @"

[/Script/Engine.RendererSettings]
r.PathTracing=False

[/Script/WindowsTargetPlatform.WindowsTargetSettings]
!D3D11TargetedShaderFormats=ClearArray
!D3D12TargetedShaderFormats=ClearArray
+D3D12TargetedShaderFormats=PCD3D_SM6
"@
        Add-Content "$work/Config/DefaultGame.ini" 'PackageCompressionLevel_TestShipping=7'
    }

    Write-Host '[2/5] Build editor modules'
    & "$batch/Build.bat" Test_DreamFXEditor Win64 Development "-Project=$project" -WaitMutex -NoHotReloadFromIDE
    if ($LASTEXITCODE) { throw "Editor build failed ($LASTEXITCODE)" }

    Write-Host '[3/5] Rebuild fur assets and UI'
    # DreamShader -All 也会遍历插件源码。仅在副本中临时隐藏该目录，保留插件资产。
    $gui = "$work/Plugins/DreamGUI/DreamSource"
    Rename-Item -LiteralPath "$gui/Shader" -NewName ShaderForCook
    try {
        & "$work/DreamSource/FX/GPUProceduralFur/build.ps1" -Engine $Engine -IsolatedShaders
    } finally {
        Rename-Item -LiteralPath "$gui/ShaderForCook" -NewName Shader
    }

    Write-Host '[4/5] Build Win64 Shipping and cook to disk'
    & "$batch/RunUAT.bat" BuildCookRun "-project=$project" -noP4 -platform=Win64 -clientconfig=Shipping -build -skipbuildeditor -cook "-map=$map" `
        '-AdditionalCookerOptions=-SkipZenStore -ddc=InstalledNoZenLocalFallback' -stage -pak -iostore -prereqs `
        -archive "-archivedirectory=$out" -nodebuginfo -unattended -utf8output
    if ($LASTEXITCODE) { throw "BuildCookRun failed ($LASTEXITCODE)" }

    Write-Host '[5/5] Verify cooked content and create ZIP'
    $content = "$work/Saved/Cooked/Windows/Test_DreamFX/Content"
    $maps = @(Get-ChildItem $content -Recurse -Filter *.umap)
    if ($maps.Count -ne 1 -or $maps[0].BaseName -ne 'L_GPUProceduralFurDemo') { throw "Unexpected maps: $maps" }
    foreach ($asset in 'Niagara/NS_GPUProceduralFur','UI/WBP_FoxPanel') {
        if (!(Test-Path "$content/GPUProceduralFur/$asset.uasset")) { throw "Missing cooked asset: $asset" }
    }
    Rename-Item "$out/Windows/Test_DreamFX.exe" FurDemo.exe
    Rename-Item "$out/Windows" FurDemo
    if ($Lite) {
        # 仅交付 x64，保留对应的 VC++ 安装程序。
        $arm = "$out/FurDemo/Engine/Extras/Redist/en-us/vc_redist.arm64.exe"
        if (Test-Path -LiteralPath $arm) { Remove-Item -LiteralPath $arm }
        $zip = "$out/FurDemo-Win64-Lite.zip"
        $level = 'Optimal'
    } else {
        $zip = "$out/FurDemo-Win64.zip"
        $level = 'Fastest'
    }
    [IO.Compression.ZipFile]::CreateFromDirectory("$out/FurDemo", $zip, $level, $true)
    $bytes = (Get-ChildItem "$out/FurDemo" -Recurse -File | Measure-Object Length -Sum).Sum
    Write-Host ('Installed {0:N1} MB, ZIP {1:N1} MB' -f ($bytes / 1e6), ((Get-Item $zip).Length / 1e6))
    Write-Host "EXE  $out/FurDemo/FurDemo.exe"
    Write-Host "ZIP  $zip"
}

New-Item -ItemType Directory -Force -Path $base | Out-Null
$log = "$base/package-$stamp.log"
try { $lock = [IO.File]::Open("$base/package.lock",'OpenOrCreate','ReadWrite','None') }
catch [IO.IOException] { throw "Cannot lock $base/package.lock. Is another package build running? $_" }
try {
    Write-Host "Log: $log"
    Invoke-FurPackaging *>&1 | Tee-Object -FilePath $log
} catch {
    Add-Content $log ($_ | Out-String)
    throw
} finally { $lock.Dispose() }
