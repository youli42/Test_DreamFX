#include "FoxDemoGameMode.h"
#include "Camera/CameraActor.h"
#include "Camera/CameraComponent.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "InputCoreTypes.h"
#include "Misc/CommandLine.h"
#include "NiagaraComponent.h"

AFoxDemoGameMode::AFoxDemoGameMode()
{
    DefaultPawnClass = nullptr;
    PlayerControllerClass = AFoxDemoController::StaticClass();
}

AFoxDemoController::AFoxDemoController()
{
    bAutoManageActiveCameraTarget = false;
}

void AFoxDemoController::BeginPlay()
{
    Super::BeginPlay();
    if (!IsLocalController()) return;
    for (TActorIterator<AActor> It(GetWorld()); It; ++It)
    {
        if (It->ActorHasTag(TEXT("FoxSubject"))) Fox = It->FindComponentByClass<UNiagaraComponent>();
        if (It->ActorHasTag(TEXT("FoxCamera"))) DemoCamera = Cast<ACameraActor>(*It);
        if (It->ActorHasTag(TEXT("FoxTrace"))) TraceMesh = *It;
    }
    if (!DemoCamera || !Fox || !TraceMesh)
    {
        UE_LOG(LogTemp, Error, TEXT("FoxDemo: missing camera, Niagara subject or trace mesh"));
        return;
    }
    Origin = Fox->GetOwner()->GetActorLocation();
    SetViewTarget(DemoCamera);
    bCapture = FParse::Param(FCommandLine::Get(), TEXT("FurCapture"));
    bShowMouseCursor = !bCapture;
    SetInputMode(FInputModeGameAndUI().SetHideCursorDuringCapture(false)
        .SetLockMouseToViewportBehavior(EMouseLockMode::DoNotLock));
    UE_LOG(LogTemp, Display, TEXT("FoxDemo ready: %s"), *GetWorld()->GetMapName());
}

void AFoxDemoController::PlayerTick(float DeltaSeconds)
{
    Super::PlayerTick(DeltaSeconds);
    if (!IsValid(DemoCamera) || !IsValid(Fox) || !IsValid(TraceMesh)) return;
    Elapsed += DeltaSeconds;
    const FVector Center = Origin + FVector(0, 0, 1.6 * FMath::Sin(1.85f * Elapsed));
    Fox->GetOwner()->SetActorLocation(Center);
    TraceMesh->SetActorTransform(Fox->GetComponentTransform());

    const bool bOrbiting = IsInputKeyDown(EKeys::RightMouseButton);
    if (bOrbiting)
    {
        float DX, DY;
        GetInputMouseDelta(DX, DY);
        Orbit += DX * .009f;
    }
    if (WasInputKeyJustPressed(EKeys::MouseScrollUp)) Distance = FMath::Max(125.f, Distance - 14.f);
    if (WasInputKeyJustPressed(EKeys::MouseScrollDown)) Distance = FMath::Min(380.f, Distance + 14.f);
    if (WasInputKeyJustPressed(EKeys::Home)) { Orbit = 0.f; Distance = 243.f; }

    // The optional unattended screenshot pass uses the same trace and bend path.
    const bool bWind = bCapture ? (Elapsed > 7.f && Elapsed < 11.f) : IsInputKeyDown(EKeys::W);
    if (bCapture) Orbit = Elapsed >= 11.f ? -.62f : 0.f;
    int32 W = 0, H = 0;
    GetViewportSize(W, H);
    if (W && H)
    {
        const float Aspect = float(W) / H;
        DemoCamera->GetCameraComponent()->SetAspectRatio(Aspect);
        DemoCamera->GetCameraComponent()->SetFieldOfView(FMath::RadiansToDegrees(
            2.f * FMath::Atan(.38f * FMath::Max(1.25f, Aspect))));
    }
    // Frame both ear tips and the near edge of the moon pool at the home distance.
    const FVector Focus = Origin + FVector(0, 0, -3);
    const FVector Offset(Distance*FMath::Sin(Orbit), Distance*FMath::Cos(Orbit), 26.f*FMath::Abs(FMath::Sin(Orbit)));
    DemoCamera->SetActorLocationAndRotation(Focus + Offset, (-Offset).Rotation());
    Fox->SetVariableVec3(TEXT("User.Wind"), FVector(bWind ? .88 : .085, 0, 0));

    FVector RayStart = Center + FVector(14,234,10);
    FVector RayDir(0,-1,0);
    const bool bPick = bCapture ? bWind : (!bOrbiting && DeprojectMousePositionToWorld(RayStart, RayDir));
    FHitResult Hit;
    const bool bHit = bPick && GetWorld()->LineTraceSingleByChannel(Hit, RayStart, RayStart+RayDir*600,
        ECC_Visibility, FCollisionQueryParams(SCENE_QUERY_STAT(FoxBrush), true)) && Hit.GetActor() == TraceMesh;
    if (bHit)
    {
        const FVector Touch = Fox->GetComponentTransform().InverseTransformPosition(Hit.ImpactPoint);
        const FVector Stroke = bTouching ? ((Touch-PreviousTouch)*(.006/FMath::Max(.001f,DeltaSeconds))).GetClampedToMaxSize(1.) : FVector::ZeroVector;
        Fox->SetVariableVec3(TEXT("User.BrushCenter"), Touch);
        Fox->SetVariableVec3(TEXT("User.Stroke"), Stroke);
        if (bCapture && !bTouching) UE_LOG(LogTemp, Display, TEXT("FoxDemo brush hit: %s"), *Touch.ToString());
        PreviousTouch = Touch;
    }
    bTouching = bHit;
    Fox->SetVariableFloat(TEXT("User.Pressure"), bHit ? 1.f : 0.f);
}
