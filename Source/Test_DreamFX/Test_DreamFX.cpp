// Copyright Epic Games, Inc. All Rights Reserved.

#include "Test_DreamFX.h"
#include "Modules/ModuleManager.h"

#if WITH_EDITOR
#include "DreamShaderCompilerInterface.h"
#include "IPythonScriptPlugin.h"
#include "Misc/CommandLine.h"
#include "Misc/CoreDelegates.h"

// dfx.ps1 filters commandlet output by the LogDreamFX prefix.
DEFINE_LOG_CATEGORY_STATIC(LogDreamFXPrerequisites, Log, All);

// DreamFX validates renderer references before writing Niagara assets. Supply
// missing project dependencies in this commandlet, before its Main executes.
static void PrepareDreamFXAssets()
{
	const FString Content = FPaths::ProjectContentDir();
	const FString FurMesh = Content / TEXT("GPUProceduralFur/Mesh");
	const FString FurScripts = FPaths::ConvertRelativePathToFull(FPaths::ProjectDir() / TEXT("DreamSource/FX/GPUProceduralFur"));
	auto RunImport = [&FurScripts](const TCHAR* Script)
	{
		IPythonScriptPlugin* Python = IPythonScriptPlugin::Get();
		if (!Python || !Python->ExecPythonCommand(*(FurScripts / Script)))
		{
			UE_LOG(LogDreamFXPrerequisites, Error, TEXT("Failed to run %s. Check PythonScriptPlugin and git lfs pull."), Script);
			return false;
		}
		return true;
	};
	if (!FPaths::FileExists(FurMesh / TEXT("SM_FurPatch.uasset")) && !RunImport(TEXT("build_patch.py")))
	{
		return;
	}
	if ((!FPaths::FileExists(FurMesh / TEXT("SM_FoxHead.uasset")) ||
		 !FPaths::FileExists(FurMesh / TEXT("T_FoxStrands.uasset"))) && !RunImport(TEXT("import_fox.py --missing-only")))
	{
		return;
	}

	// Only the materials required by Niagara. Build functions before their
	// consumers and the instance after its parent. Leave existing assets alone.
	for (const TCHAR* Source : {
		TEXT("Boids/Material/M_BoidsArrow.dss"),
		TEXT("Boids/Material/M_BoidsCellCount.dss"),
		TEXT("GPUProceduralFur/Material/M_FoxEyes.dss"),
		TEXT("GPUProceduralFur/Material/M_FurUndercoat.dss"),
		TEXT("GPUProceduralFur/Material/M_FurRibbon.dss"),
		TEXT("NiagaraDistort/Material/MF/MF_Distort_StencilMask.dss"),
		TEXT("NiagaraDistort/Material/MF/MF_Distort_UVOffset.dss"),
		TEXT("NiagaraDistort/Material/M_Distort_Sprite.dss"),
		TEXT("NiagaraDistort/Material/MI/MI_Distort_Sprite_Default.dsi"),
		TEXT("Transit/Material/M_DiveShard.dss") })
	{
		if (FPaths::FileExists(FPaths::ChangeExtension(Content / Source, TEXT("uasset"))))
		{
			continue;
		}
		UE::DreamShader::IDreamShaderCompiler* Compiler = UE::DreamShader::GetDreamShaderCompiler();
		if (!Compiler)
		{
			UE_LOG(LogDreamFXPrerequisites, Error, TEXT("DreamShader compiler unavailable for %s"), Source);
			return;
		}
		UE::DreamShader::FDreamShaderCompileRequest Request;
		Request.SourceFilePath = FPaths::ConvertRelativePathToFull(FPaths::ProjectDir() / TEXT("DreamSource/Shader") / Source);
		const auto Result = Compiler->CompileAssets(Request);
		if (!Result.bSucceeded)
		{
			UE_LOG(LogDreamFXPrerequisites, Error, TEXT("%s failed: %s"), Source, *Result.Message.ToString());
			return;
		}
	}
}
#endif

class FTestDreamFXModule : public FDefaultGameModuleImpl
{
#if WITH_EDITOR
	FDelegateHandle PrepareHandle;

	void StartupModule() override
	{
		// dfx.ps1 maps build -All -Force to -run=DreamFX -Force without -File.
		const TCHAR* Args = FCommandLine::Get();
		FString Commandlet, File;
		if (IsRunningCommandlet() && FParse::Value(Args, TEXT("-run="), Commandlet) &&
			Commandlet.Equals(TEXT("DreamFX"), ESearchCase::IgnoreCase) && FParse::Param(Args, TEXT("Force")) &&
			!FParse::Value(Args, TEXT("-File="), File) && !FParse::Param(Args, TEXT("NoSave")) &&
			!FParse::Param(Args, TEXT("Verify")) && !FParse::Param(Args, TEXT("Lint")))
		{
			PrepareHandle = FCoreDelegates::OnCommandletPreMain.AddStatic(PrepareDreamFXAssets);
		}
	}

	void ShutdownModule() override
	{
		FCoreDelegates::OnCommandletPreMain.Remove(PrepareHandle);
	}
#endif
};

IMPLEMENT_PRIMARY_GAME_MODULE(FTestDreamFXModule, Test_DreamFX, "Test_DreamFX");
