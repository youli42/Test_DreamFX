#pragma once

#include "CoreMinimal.h"
#include "Camera/CameraModifier.h"
#include "GameFramework/Actor.h"
#include "GridDive.generated.h"

class UNiagaraComponent;
class UNiagaraSystem;
class SImage;

UCLASS()
class UGridDiveLens : public UCameraModifier
{
    GENERATED_BODY()
public:
    float ExtraDegrees = 0.f;
    virtual bool ModifyCamera(float DeltaTime, FMinimalViewInfo& POV) override;
};

DECLARE_DYNAMIC_MULTICAST_DELEGATE(FGridDiveEvent);

UCLASS()
class TEST_DREAMFX_API AGridDive : public AActor
{
    GENERATED_BODY()
public:
    AGridDive();
    virtual void BeginPlay() override;
    virtual void Tick(float DeltaSeconds) override;
    virtual void EndPlay(const EEndPlayReason::Type Reason) override;

    UPROPERTY(EditAnywhere, Category="Transit")
    bool bAutoPlay = true;

    UPROPERTY(EditAnywhere, Category="Transit", meta=(ClampMin="0.1"))
    float Duration = 2.2f;

    UPROPERTY(EditAnywhere, Category="Transit", meta=(ClampMin="0", ClampMax="45"))
    float FOVBoost = 22.f;

    UPROPERTY(EditAnywhere, Category="Transit")
    TSoftObjectPtr<UMaterialInterface> Tunnel;

    UPROPERTY(EditAnywhere, Category="Transit")
    TSoftObjectPtr<UNiagaraSystem> Fragments;

    UPROPERTY(BlueprintAssignable, Category="Transit")
    FGridDiveEvent OnCovered;

    UPROPERTY(BlueprintAssignable, Category="Transit")
    FGridDiveEvent OnFinished;

    UFUNCTION(BlueprintCallable, Category="Transit")
    bool PlayDive();

    UFUNCTION(BlueprintCallable, Category="Transit")
    void StopDive();

private:
    UPROPERTY(Transient)
    TObjectPtr<UMaterialInstanceDynamic> Overlay;

    UPROPERTY(Transient)
    TObjectPtr<UNiagaraComponent> Shards;

    UPROPERTY(Transient)
    TObjectPtr<UGridDiveLens> Lens;

    TWeakObjectPtr<APlayerCameraManager> Camera;
    TWeakObjectPtr<ULocalPlayer> Player;
    TSharedPtr<SImage> Image;
    TSharedPtr<FSlateBrush> Brush;
    float Progress = 0.f;
};
