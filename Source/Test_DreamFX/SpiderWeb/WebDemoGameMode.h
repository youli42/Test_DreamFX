#pragma once

#include "CoreMinimal.h"
#include "GameFramework/GameModeBase.h"
#include "GameFramework/HUD.h"
#include "GameFramework/PlayerController.h"
#include "WebDemoGameMode.generated.h"

UCLASS()
class AWebDemoGameMode : public AGameModeBase
{
    GENERATED_BODY()
public:
    AWebDemoGameMode();
};

UCLASS()
class AWebDemoController : public APlayerController
{
    GENERATED_BODY()
public:
    AWebDemoController();
    virtual void BeginPlay() override;
    virtual void PlayerTick(float DeltaSeconds) override;
    bool IsSlow() const { return bSlow; }
    bool IsFusion() const { return bFusion; }

private:
    UPROPERTY(Transient)
    TObjectPtr<class ACameraActor> DemoCamera;

    UPROPERTY(Transient)
    TObjectPtr<class UMaterialInterface> WebMaterial;

    UPROPERTY(Transient)
    TObjectPtr<class UMaterialInterface> FusionMaterial;

    // The level's six authored decals supply transforms and dimensions.
    UPROPERTY(Transient)
    TArray<TObjectPtr<class UDecalComponent>> Projectors;

    UPROPERTY(Transient)
    TArray<TObjectPtr<class UDecalComponent>> Webs;

    struct FStation
    {
        FName Tag;
        TArray<FLinearColor> Impacts; // XY surface cm, game time, inverse duration
        double Stretch = 1.0;
    };
    TArray<FStation> Stations;

    void SetShot(int32 Index);
    void Fly(float DeltaSeconds);
    void PlaceWeb(int32 Index, const FVector& Point);
    void ClearWebs();
    void TraceAt(const FVector2D& Offset);
    void FireNext();
    void Replay();
    void CaptureFrame();

    bool bSlow = false;
    bool bFusion = true;
    int32 VolleyIndex = 0;
    double NextImpact = 0;
    double NextDrag = 0;
    int32 CaptureIndex = -1;
};

UCLASS()
class AWebDemoHUD : public AHUD
{
    GENERATED_BODY()
public:
    void ShowGuide();
    void RefreshGuide();
    void ToggleGuide();
private:
    UPROPERTY(Transient)
    TObjectPtr<class UDreamUserWidget> Guide;
};
