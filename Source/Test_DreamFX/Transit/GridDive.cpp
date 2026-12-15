#include "GridDive.h"
#include "Camera/PlayerCameraManager.h"
#include "Engine/GameViewportClient.h"
#include "Engine/LocalPlayer.h"
#include "Engine/World.h"
#include "GameFramework/PlayerController.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "NiagaraComponent.h"
#include "NiagaraSystem.h"
#include "Widgets/Images/SImage.h"

bool UGridDiveLens::ModifyCamera(float DeltaTime, FMinimalViewInfo& POV)
{
    POV.FOV += FMath::Min(ExtraDegrees, FMath::Max(0.f, 150.f - POV.FOV));
    return false;
}

AGridDive::AGridDive()
{
    PrimaryActorTick.bCanEverTick = true;
    PrimaryActorTick.bStartWithTickEnabled = false;
    PrimaryActorTick.TickGroup = TG_PostUpdateWork;
    Shards = CreateDefaultSubobject<UNiagaraComponent>(TEXT("Shards"));
    SetRootComponent(Shards);
    Shards->SetAutoActivate(false);
    Tunnel = FSoftObjectPath(TEXT("/Game/Transit/Material/M_GridDive.M_GridDive"));
    Fragments = FSoftObjectPath(TEXT("/Game/Transit/Niagara/NS_DiveShards.NS_DiveShards"));
}

void AGridDive::BeginPlay()
{
    Super::BeginPlay();
    if (bAutoPlay)
    {
        PlayDive();
    }
}

bool AGridDive::PlayDive()
{
    APlayerController* PC = GetWorld()->GetFirstPlayerController();
    ULocalPlayer* Local = PC ? PC->GetLocalPlayer() : nullptr;
    if (!Local || !Local->ViewportClient || !PC->PlayerCameraManager || Image)
    {
        return false;
    }
    UMaterialInterface* Material = Tunnel.LoadSynchronous();
    if (!Material)
    {
        UE_LOG(LogTemp, Warning, TEXT("GridDive requires the Transit material. Build M_GridDive.dss first."));
        return false;
    }
    Player = Local;
    Camera = PC->PlayerCameraManager;
    Progress = 0.f;
    Overlay = UMaterialInstanceDynamic::Create(Material, this);
    Overlay->SetScalarParameterValue(TEXT("Progress"), Progress);
    Brush = MakeShared<FSlateBrush>();
    Brush->DrawAs = ESlateBrushDrawType::Image;
    Brush->SetResourceObject(Overlay);
    Image = SNew(SImage).Image(Brush.Get()).Visibility(EVisibility::HitTestInvisible);
    Local->ViewportClient->AddViewportWidgetForPlayer(Local, Image.ToSharedRef(), 100);
    Lens = Cast<UGridDiveLens>(Camera->AddNewCameraModifier(UGridDiveLens::StaticClass()));
    if (UNiagaraSystem* System = Fragments.LoadSynchronous())
    {
        Shards->SetAsset(System);
        Shards->SetVariableFloat(TEXT("User.Progress"), Progress);
        Shards->Activate(true);
    }
    SetActorTickEnabled(true);
    return true;
}

void AGridDive::Tick(float DeltaSeconds)
{
    Super::Tick(DeltaSeconds);
    if (!Camera.IsValid() || !Player.IsValid() || !Player->ViewportClient || !Overlay)
    {
        StopDive();
        return;
    }
    const float Previous = Progress;
    const float Next = Progress + DeltaSeconds / FMath::Max(Duration, 0.1f);
    // Show at least one covered frame even if a long frame crosses the midpoint.
    Progress = Previous < 0.5f ? FMath::Min(Next, 0.5f) : FMath::Min(Next, 1.f);
    FVector2D Size;
    Player->ViewportClient->GetViewportSize(Size);
    Size *= Player->Size;
    if (Size.Y > 0)
    {
        Overlay->SetScalarParameterValue(TEXT("Aspect"), Size.X / Size.Y);
    }
    Overlay->SetScalarParameterValue(TEXT("Progress"), Progress);
    Shards->SetWorldLocationAndRotation(Camera->GetCameraLocation(), Camera->GetCameraRotation());
    Shards->SetVariableFloat(TEXT("User.Progress"), Progress);
    if (Lens)
    {
        Lens->ExtraDegrees = FOVBoost * FMath::SmoothStep(0.f, 0.35f, Progress)
            * (1.f - FMath::SmoothStep(0.72f, 1.f, Progress));
    }
    if (Previous < 0.5f && Progress >= 0.5f)
    {
        OnCovered.Broadcast();
    }
    else if (Progress >= 1.f)
    {
        StopDive();
        OnFinished.Broadcast();
    }
}

void AGridDive::StopDive()
{
    SetActorTickEnabled(false);
    Shards->DeactivateImmediate();
    if (Lens && Camera.IsValid())
    {
        Camera->RemoveCameraModifier(Lens);
    }
    if (Image)
    {
        Image->SetImage(nullptr);
        if (Player.IsValid() && Player->ViewportClient)
        {
            Player->ViewportClient->RemoveViewportWidgetForPlayer(Player.Get(), Image.ToSharedRef());
        }
    }
    Image.Reset();
    Brush.Reset();
    Lens = nullptr;
    Overlay = nullptr;
    Camera.Reset();
    Player.Reset();
}

void AGridDive::EndPlay(const EEndPlayReason::Type Reason)
{
    StopDive();
    Super::EndPlay(Reason);
}

#if !UE_BUILD_SHIPPING
static FAutoConsoleCommandWithWorld PreviewGridDive(
    TEXT("Transit.GridDive"), TEXT("Preview a single Grid Dive in a game world."),
    FConsoleCommandWithWorldDelegate::CreateLambda([](UWorld* World)
    {
        if (World && World->IsGameWorld())
        {
            if (AGridDive* Dive = World->SpawnActor<AGridDive>())
            {
                Dive->SetLifeSpan(Dive->Duration + 1.f);
            }
        }
    }));
#endif
