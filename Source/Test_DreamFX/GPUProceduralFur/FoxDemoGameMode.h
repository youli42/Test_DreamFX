// 声明绒狐演示的游戏模式和控制器，保存镜头、触摸、风力与身体回弹的跨帧状态。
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

    UPROPERTY(Transient)
    TObjectPtr<class UDreamUserWidget> Panel;
    enum class EAction { Front, Ear, Face, Reset, Touch, Orbit, Wind, Blow, Options,
        Violet, Amber, Rose, Ice, Tangent, Light, Normal, Ultra, None };
    EAction ActiveView = EAction::Front, Hovered = EAction::None;
    EAction Coat = EAction::Violet, Quality = EAction::Normal;
    bool bOptionsOpen = false;
    void ApplyCoat(bool Rebuild);
    void CreatePanel();
    void RefreshPanel();
    void UpdatePointer(float Dt, bool Swiping);
    UPROPERTY(Transient)
    TObjectPtr<class UDreamWidget> Ring;
    UPROPERTY(Transient)
    TObjectPtr<class UDreamWidget> Dot;
    UPROPERTY(Transient)
    TArray<TObjectPtr<class UDreamWidget>> Trail;
    float TrailLife = 0.f;
    FVector2D TrailHead = FVector2D::ZeroVector;
    void RunAction(EAction Action);
    void ReplayClick(EAction Action);

    // Tool 是用户选择的工具，Drag 是本次按下后实际执行的动作。
    enum class ETool { Touch, Orbit, Wind };
    enum class EDrag { None, Pet, Rotate, Pan, Swipe };
    struct FView
    {
        FVector Focus = FVector(0, 0, -3);
        float Yaw = 0, Pitch = 0, Radius = 243;
    };
    FView View, FromView, ToView;
    float BlendTime = 1, Zoom = 243;
    ETool Tool = ETool::Touch;
    EDrag Drag = EDrag::None;
    FVector2D LastCursor = FVector2D::ZeroVector;
    FVector Origin = FVector::ZeroVector, PreviousTouch = FVector::ZeroVector;
    FVector SmoothedStroke = FVector::ZeroVector;
    // 这里模拟头部整体的平移和倾斜，单个毛簇的弯曲由 GPU 上的 FurBend 保存。
    FVector Offset = FVector::ZeroVector, Speed = FVector::ZeroVector;
    FVector Tilt = FVector::ZeroVector, TiltRate = FVector::ZeroVector;
    FVector WindDir = FVector::ForwardVector, Expression = FVector::ZeroVector;
    FVector EyeTarget = FVector::ZeroVector;
    FVector LastInertia = FVector::ZeroVector;
    bool bSyncParameters = true;
    float EyeTime = 0, Gust = 0, Elapsed = 0;
    float BrushPressure = 0, PressRemaining = 0;
    bool bTouching = false, bCapture = false;

    void SetTool(ETool Next);
    void SetShot(int32 Shot);
    void UpdateView(float Dt, float Aspect);
    void Blow(const FVector& Direction, float Strength);
    void HandleDrag(FVector2D Cursor, bool Left, bool Right, bool Pressed, bool Shift, float Dt, float Height);
    void Animate(float Dt, FVector Push);
};
