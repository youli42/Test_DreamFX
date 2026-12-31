#Requires -Version 7.2
<#
.SYNOPSIS
    在真实 Test_DreamFX 工程运行 DreamGUI Quick。请先关闭工程编辑器，测试期间不要烘焙或打包。
.EXAMPLE
    pwsh -NoProfile -File Tools/Invoke-DreamGUIQuick.ps1
.EXAMPLE
    pwsh -NoProfile -File Tools/Invoke-DreamGUIQuick.ps1 -Focused -NoBuild
.NOTES
    -Focused 只运行旧资产兼容性、调色板和文字预设四项，默认运行完整 Quick。
    -NoBuild 仅适用于已编译的编辑器。报告位于 Saved/DreamGUITestReports。
    若进程被强制终止，请在编辑器退出后检查 Content/DreamGUIFixtures，
    将测试副本移出 Content，并将 Saved/DreamGUIQuick/DefaultDreamGUI.ini.original
    （如有）还原至 Config/DefaultDreamGUI.ini。脚本不会覆盖上一次遗留的备份。
#>
param([string]$Engine = $env:DREAMGUI_ENGINE, [switch]$Focused, [switch]$NoBuild)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$project = Join-Path $root 'Test_DreamFX.uproject'
if (!$Engine) {
    $version = (Get-Content $project -Raw | ConvertFrom-Json).EngineAssociation
    $Engine = "$env:ProgramFiles/Epic Games/UE_$version"
}
$tools = Join-Path $root 'Plugins/DreamGUI/Tools'
. "$tools/Tests/EditorHolders.ps1"
if ((Get-DreamGUIEditorHolders -UProject $project).Holders) { throw 'Close Test_DreamFX before running Quick.' }

if (!$NoBuild) {
    & "$Engine/Engine/Build/BatchFiles/Build.bat" Test_DreamFXEditor Win64 Development "-Project=$project" -WaitMutex -NoUBA -NoHotReloadFromIDE
    if ($LASTEXITCODE) { throw "Editor build failed ($LASTEXITCODE)." }
}

$options = @()
if ($Focused) {
    $tests = @(
        'DreamGUI.Compatibility.TheOldAssetFixturesHoldWhatTheSnapshotTakenWhenTheyWereSavedRecords'
        'DreamGUI.Compatibility.TheOldAssetFixturesLoadCleanAndCompileWithoutAWarning'
        'DreamGUI.Designer.ColorPicking.TheProjectPaletteIsAddedToUsedAndTakenFrom'
        'DreamGUI.Designer.PresetLibrary.TheShelvesHoldTheProjectsTextPresetsAndTheyAreKeptAndRemoved'
    )
    $filter = ($tests | ForEach-Object { '^' + $_ + '$' }) -join '+'
    $options = @('-Filter', $filter, '-MinTests', $tests.Count)
}

$fixtures = Join-Path $root 'Content/DreamGUIFixtures'
$config = Join-Path $root 'Config/DefaultDreamGUI.ini'
$work = Join-Path $root 'Saved/DreamGUIQuick'
$backup = Join-Path $work 'DefaultDreamGUI.ini.original'
if ((Test-Path $fixtures) -or (Test-Path $backup)) { throw "Existing fixtures or backup. Inspect $fixtures and $backup before retrying." }
New-Item -ItemType Directory -Force -Path $work | Out-Null
$stage = Join-Path $work ([guid]::NewGuid().ToString('N'))
Copy-Item -LiteralPath "$tools/TestHost/Template/Content/DreamGUIFixtures" -Destination $stage -Recurse
$previousArgs = ${env:UE-CmdLineArgs}
$hadConfig = Test-Path -LiteralPath $config
[IO.Directory]::Move($stage, $fixtures)
try {
    if ($hadConfig) { [IO.File]::Move($config, $backup) }
    try {
        # UE suppresses ini writes with -multiprocess. Isolate generated settings under Saved.
        ${env:UE-CmdLineArgs} = "-ddc=InstalledNoZenLocalFallback -culture=en -UserDir=""$work/User"""
        & pwsh -NoProfile -File "$tools/Tests/Invoke-DreamGUITests.ps1" -Project $project -Engine $Engine -Preset Quick -NoBuild @options
        $result = $LASTEXITCODE
    } finally {
        ${env:UE-CmdLineArgs} = $previousArgs
        if (Test-Path $config) { [IO.File]::Move($config, "$stage.ini") }
        if ($hadConfig) { [IO.File]::Move($backup, $config) }
    }
} finally {
    [IO.Directory]::Move($fixtures, $stage)
}
exit $result
