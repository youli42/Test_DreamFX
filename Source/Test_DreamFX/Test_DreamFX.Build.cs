// Copyright Epic Games, Inc. All Rights Reserved.

using UnrealBuildTool;

public class Test_DreamFX : ModuleRules
{
	public Test_DreamFX(ReadOnlyTargetRules Target) : base(Target)
	{
		PCHUsage = PCHUsageMode.UseExplicitOrSharedPCHs;
	
		PublicDependencyModuleNames.AddRange(new string[] { "Core", "CoreUObject", "Engine", "InputCore", "EnhancedInput" });

		PrivateDependencyModuleNames.AddRange(new string[] { "Niagara", "AssetRegistry", "Slate", "SlateCore", "DreamGUI", "DreamGUIControls", "DreamGUIInput" });

		if (Target.bBuildEditor)
		{
			PrivateDependencyModuleNames.AddRange(new[] { "DreamShader", "PythonScriptPlugin" });
		}

		// Uncomment if you are using online features
		// PrivateDependencyModuleNames.Add("OnlineSubsystem");

		// To include OnlineSubsystemSteam, add it to the plugins section in your uproject file with the Enabled attribute set to true
	}
}
