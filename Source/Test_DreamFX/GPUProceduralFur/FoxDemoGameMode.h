#pragma once

#include "CoreMinimal.h"
#include "GameFramework/GameModeBase.h"
#include "GameFramework/PlayerController.h"
#include "FoxDemoGameMode.generated.h"

class ACameraActor;
class UNiagaraComponent;

UCLASS()
class TEST_DREAMFX_API AFoxDemoGameMode : public AGameModeBase
{
    GENERATED_BODY()
public:
    AFoxDemoGameMode();
};

UCLASS()
class TEST_DREAMFX_API AFoxDemoController : public APlayerController
{
    GENERATED_BODY()
public:
    AFoxDemoController();
    virtual void BeginPlay() override;
    virtual void PlayerTick(float DeltaSeconds) override;

private:
    UPROPERTY(Transient)
    TObjectPtr<ACameraActor> DemoCamera;
    UPROPERTY(Transient)
    TObjectPtr<AActor> TraceMesh;
    UPROPERTY(Transient)
    TObjectPtr<UNiagaraComponent> Fox;

    FVector Origin = FVector::ZeroVector;
    FVector PreviousTouch = FVector::ZeroVector;
    float Elapsed = 0.f;
    float Orbit = 0.f;
    float Distance = 243.f;
    bool bTouching = false;
    bool bCapture = false;
};
