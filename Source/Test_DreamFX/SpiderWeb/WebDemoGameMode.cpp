#include "WebDemoGameMode.h"
#include "Camera/CameraActor.h"
#include "Camera/CameraComponent.h"
#include "Components/DecalComponent.h"
#include "DreamUIBPLibrary.h"
#include "Core/DreamUserWidget.h"
#include "Core/Components/DreamText.h"
#include "Engine/DecalActor.h"
#include "Engine/Engine.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Kismet/GameplayStatics.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "Misc/CommandLine.h"
#include "UnrealClient.h"

namespace
{
    constexpr int32 StationCount = 6;
    constexpr int32 MaxHubs = 8; // M_WebFusion Hit0 ... Hit7
    const FVector2D Volley[] = {{-170,-30},{-12,136},{166,24},{6,-139}};
    constexpr int32 VolleySize = UE_ARRAY_COUNT(Volley);
}

AWebDemoGameMode::AWebDemoGameMode()
{
    DefaultPawnClass = nullptr;
    PlayerControllerClass = AWebDemoController::StaticClass();
    HUDClass = AWebDemoHUD::StaticClass();
}

AWebDemoController::AWebDemoController()
{
    bAutoManageActiveCameraTarget = false;
}

void AWebDemoController::BeginPlay()
{
    Super::BeginPlay();
    if (!IsLocalController()) return;

    WebMaterial = LoadObject<UMaterialInterface>(nullptr, TEXT("/Game/SpiderWeb/Material/M_WebDecal.M_WebDecal"));
    FusionMaterial = LoadObject<UMaterialInterface>(nullptr, TEXT("/Game/SpiderWeb/Material/M_WebFusion.M_WebFusion"));
    if (!WebMaterial || !FusionMaterial)
    {
        UE_LOG(LogTemp, Error, TEXT("WebDemo: missing materials. Run SpiderWeb/preview.ps1 -Build."));
        return;
    }

    Stations.SetNum(StationCount);
    Projectors.SetNum(StationCount);
    Webs.SetNum(StationCount);
    for (int32 I=0; I<StationCount; ++I)
        Stations[I].Tag = FName(*FString::Printf(TEXT("WebTarget%d"), I+1));
    // Convert the 45-degree projector's local Z to stair slope or folded surface distance.
    Stations[2].Stretch = 1.0 / FMath::Cos(UE_DOUBLE_PI/4.0 - FMath::Atan2(26.0,60.0));
    Stations[5].Stretch = FMath::Sqrt(2.0);
    for (TActorIterator<ADecalActor> It(GetWorld()); It; ++It)
    {
        for (int32 I=0; I<StationCount; ++I)
        {
            if (It->ActorHasTag(Stations[I].Tag))
            {
                Projectors[I] = It->GetDecal();
                Projectors[I]->SetVisibility(false);
                break;
            }
        }
    }
    for (int32 I=0; I<StationCount; ++I)
    {
        if (!Projectors[I])
        {
            UE_LOG(LogTemp, Error, TEXT("WebDemo: missing decal tagged %s in L_SpiderWebDemo"), *Stations[I].Tag.ToString());
            return;
        }
    }

    DemoCamera = GetWorld()->SpawnActor<ACameraActor>();
    DemoCamera->GetCameraComponent()->bConstrainAspectRatio = false;
    SetShot(0);
    SetViewTarget(DemoCamera);
    if (auto* GuideHUD = Cast<AWebDemoHUD>(GetHUD())) GuideHUD->ShowGuide();
    if (FParse::Param(FCommandLine::Get(), TEXT("WebCapture")))
    {
        CaptureIndex = 0;
    }
    else
    {
        bShowMouseCursor = true;
        SetInputMode(FInputModeGameAndUI().SetHideCursorDuringCapture(false)
            .SetLockMouseToViewportBehavior(EMouseLockMode::DoNotLock));
        Replay();
    }
}

void AWebDemoController::SetShot(int32 Index)
{
    static const FRotator Views[] = {
        {-38,0,0}, {-58,0,0}, {-36,34,0}, {-33,-38,0},
        {-8,12,0}, {-42,-24,0}, {-31,-24,0}
    };
    const FVector Focus = Index ? Projectors[Index-1]->GetComponentLocation() : FVector(380,0,400);
    const FRotator Look = Views[Index];
    const double Distance = Index == 0 ? 3950 : 1830;
    DemoCamera->GetCameraComponent()->SetFieldOfView(Index == 0 ? 61.f : 52.f);
    DemoCamera->SetActorLocationAndRotation(Focus-Look.Vector()*Distance, Look);
}

void AWebDemoController::Fly(float DeltaSeconds)
{
    FRotator Look = DemoCamera->GetActorRotation();
    if (IsInputKeyDown(EKeys::RightMouseButton))
    {
        float DX, DY;
        GetInputMouseDelta(DX,DY);
        Look.Yaw += DX*0.18;
        Look.Pitch = FMath::Clamp(Look.Pitch+DY*0.18,-89.0,89.0);
    }
    const auto Axis = [this](FKey Pos, FKey Neg) { return int32(IsInputKeyDown(Pos))-int32(IsInputKeyDown(Neg)); };
    const FVector Forward = Look.Vector();
    const FVector Right = FRotationMatrix(Look).GetUnitAxis(EAxis::Y);
    const FVector Travel = Forward*Axis(EKeys::W,EKeys::S) + Right*Axis(EKeys::D,EKeys::A)
        + FVector::UpVector*Axis(EKeys::E,EKeys::Q);
    const double Speed = IsInputKeyDown(EKeys::LeftShift) ? 2100 : 780;
    const double Scroll = GetInputAnalogKeyState(EKeys::MouseWheelAxis);
    const FVector Delta = Travel.GetSafeNormal()*(Speed*DeltaSeconds) + Forward*(120*Scroll);
    DemoCamera->SetActorLocationAndRotation(DemoCamera->GetActorLocation()+Delta,Look);
}

void AWebDemoController::PlaceWeb(int32 Index, const FVector& Point)
{
    auto& Station = Stations[Index];
    auto& Web = Webs[Index];
    const FTransform Box = Projectors[Index]->GetTransformIncludingDecalSize();
    const FVector Size = Box.GetScale3D();
    if (!bFusion)
    {
        if (Web) Web->DestroyComponent();
        const FVector SingleSize(Size.X,275,275/Station.Stretch);
        Web = UGameplayStatics::SpawnDecalAtLocation(this,WebMaterial,SingleSize,Point,Box.Rotator());
        if (!Web) return;
        Web->SetFadeScreenSize(0);
        auto* Mat = Web->CreateDynamicMaterialInstance();
        Mat->SetScalarParameterValue(TEXT("StartTime"),GetWorld()->GetTimeSeconds());
        if (bSlow) Mat->SetScalarParameterValue(TEXT("Duration"),1.8f);
        return;
    }

    // UE decal UVs span local Z and Y. All meshes of a station share one transform.
    const FVector Local = Box.InverseTransformPositionNoScale(Point);
    const FVector2D Offset(Local.Z*Station.Stretch,Local.Y);
    auto& Points = Station.Impacts;
    for (const FLinearColor& P : Points)
        if (FVector2D::DistSquared(Offset,FVector2D(P.R,P.G)) < FMath::Square(60.0)) return;

    if (!Web)
    {
        Web = UGameplayStatics::SpawnDecalAtLocation(this,FusionMaterial,Size,Box.GetLocation(),Box.Rotator());
        if (!Web) return;
        Web->SetFadeScreenSize(0);
        auto* Dynamic = Web->CreateDynamicMaterialInstance();
        Dynamic->SetVectorParameterValue(TEXT("HalfSize"),FLinearColor(Size.Z*Station.Stretch,Size.Y,0,0));
        // Leave some room for the strands to turn down the dome and the wall edges.
        if (Index == 3 || Index == 4)
            Dynamic->SetScalarParameterValue(TEXT("Radius"), Index == 3 ? 178.f : 166.f);
    }
    if (Points.Num() == MaxHubs) Points.RemoveAt(0);
    Points.Emplace(Offset.X,Offset.Y,GetWorld()->GetTimeSeconds(),1.f/(bSlow ? 0.72f : 0.36f));
    auto* Dynamic = CastChecked<UMaterialInstanceDynamic>(Web->GetDecalMaterial());
    for (int32 I=0; I<Points.Num(); ++I)
        Dynamic->SetVectorParameterValue(FName(*FString::Printf(TEXT("Hit%d"), I)), Points[I]);
}

void AWebDemoController::ClearWebs()
{
    VolleyIndex = VolleySize;
    for (int32 I=0; I<StationCount; ++I)
    {
        if (Webs[I]) Webs[I]->DestroyComponent();
        Webs[I] = nullptr;
        Stations[I].Impacts.Reset();
    }
}

void AWebDemoController::Replay()
{
    ClearWebs();
    if (auto* GuideHUD = Cast<AWebDemoHUD>(GetHUD())) GuideHUD->RefreshGuide();
    VolleyIndex = 0;
    NextImpact = 0;
    FireNext();
}

void AWebDemoController::FireNext()
{
    if (VolleyIndex >= VolleySize || GetWorld()->GetTimeSeconds() < NextImpact) return;
    TraceAt(bFusion ? Volley[VolleyIndex] : FVector2D::ZeroVector);
    VolleyIndex = bFusion ? VolleyIndex+1 : VolleySize;
    NextImpact = GetWorld()->GetTimeSeconds() + (bSlow ? 0.54 : 0.38);
}

void AWebDemoController::TraceAt(const FVector2D& Offset)
{
    // Fire parallel to each projector. A world-down ray would miss walls and risers.
    for (int32 I=0; I<StationCount; ++I)
    {
        const FTransform Box = Projectors[I]->GetTransformIncludingDecalSize();
        const double Spread = I == 3 ? 0.80 : (I == 4 ? 0.72 : 1.0);
        const FVector Center = Box.TransformPositionNoScale(FVector(0,Offset.Y,Offset.X/Stations[I].Stretch)*Spread);
        const FVector Ray = Box.GetUnitAxis(EAxis::X)*(Box.GetScale3D().X+2);
        FHitResult Hit;
        if (GetWorld()->LineTraceSingleByChannel(Hit,Center-Ray,Center+Ray,ECC_Visibility,
            FCollisionQueryParams(SCENE_QUERY_STAT(WebReplay),true)) && Hit.GetActor() &&
            Hit.GetActor()->ActorHasTag(Stations[I].Tag))
        {
            PlaceWeb(I,Hit.ImpactPoint);
        }
        else
        {
            UE_LOG(LogTemp, Warning, TEXT("WebDemo: trace missed %s"), *Stations[I].Tag.ToString());
        }
    }
}

void AWebDemoController::PlayerTick(float DeltaSeconds)
{
    Super::PlayerTick(DeltaSeconds);
    if (!DemoCamera) return;
    if (CaptureIndex >= 0)
    {
        CaptureFrame();
        return;
    }
    Fly(DeltaSeconds);
    if (WasInputKeyJustPressed(EKeys::H))
        if (auto* GuideHUD = Cast<AWebDemoHUD>(GetHUD())) GuideHUD->ToggleGuide();
    if (WasInputKeyJustPressed(EKeys::LeftMouseButton) ||
        (bFusion && IsInputKeyDown(EKeys::LeftMouseButton) && GetWorld()->GetTimeSeconds() >= NextDrag))
    {
        NextDrag = GetWorld()->GetTimeSeconds()+0.14;
        FHitResult Hit;
        if (GetHitResultUnderCursorByChannel(UEngineTypes::ConvertToTraceType(ECC_Visibility), true, Hit) && Hit.GetActor())
        {
            for (int32 I=0; I<StationCount; ++I)
            {
                if (Hit.GetActor()->ActorHasTag(Stations[I].Tag))
                {
                    VolleyIndex = VolleySize;
                    PlaceWeb(I,Hit.ImpactPoint);
                    break;
                }
            }
        }
    }
    if (WasInputKeyJustPressed(EKeys::C)) ClearWebs();
    if (WasInputKeyJustPressed(EKeys::V))
    {
        bFusion = !bFusion;
        Replay();
    }
    if (WasInputKeyJustPressed(EKeys::SpaceBar))
    {
        bSlow = !bSlow;
        Replay();
    }
    if (WasInputKeyJustPressed(EKeys::R)) Replay();
    static const FKey Keys[] = {EKeys::Zero,EKeys::One,EKeys::Two,EKeys::Three,EKeys::Four,EKeys::Five,EKeys::Six};
    for (int32 I=0; I<=StationCount; ++I)
        if (WasInputKeyJustPressed(Keys[I])) SetShot(I);
    FireNext();
}

// Fixed 30 fps offscreen run with a warm-up before the first shot.
void AWebDemoController::CaptureFrame()
{
    const int32 Frame = CaptureIndex++ - 90;
    if (Frame < 0) return;
    if (Frame >= 420)
    {
        FPlatformMisc::RequestExit(false);
        return;
    }
    if (Frame % 60 == 0)
    {
        SetShot(Frame / 60);
        Replay();
    }
    FireNext();
    if (Frame % 60 == 59)
    {
        for (int32 I=0; I<StationCount; ++I)
            UE_LOG(LogTemp, Display, TEXT("WebDemo: shot %d target %d hubs %d"), Frame/60, I+1, Stations[I].Impacts.Num());
    }
    const FString File = FPaths::ProjectSavedDir() / FString::Printf(TEXT("WebGallery/Web%04d.png"), Frame);
    FScreenshotRequest::RequestScreenshot(File, false, false);
}

void AWebDemoHUD::ShowGuide()
{
    auto* WidgetClass = LoadClass<UDreamUserWidget>(nullptr,
        TEXT("/Game/SpiderWeb/UI/WBP_WebGuide.WBP_WebGuide_C"));
    if (WidgetClass)
        Guide = Cast<UDreamUserWidget>(UDreamUIBPLibrary::AddWidgetOfClassToViewport(PlayerOwner, WidgetClass));
    if (!Guide)
        UE_LOG(LogTemp, Error, TEXT("WebDemo: rebuild WBP_WebGuide via preview.ps1 -Build"));
    RefreshGuide();
}

void AWebDemoHUD::RefreshGuide()
{
    const auto* PC = Cast<AWebDemoController>(PlayerOwner);
    auto* Node = Guide ? Guide->GetWidgetFromName(TEXT("Mode")) : nullptr;
    auto* Label = Node ? Node->GetVisual<UDreamText>() : nullptr;
    if (!PC || !Label) return;
    Label->SetText(FText::FromString(FString::Printf(TEXT("%s    ·    %s"),
        PC->IsFusion() ? TEXT("融合模式") : TEXT("单网模式"),
        PC->IsSlow() ? (PC->IsFusion() ? TEXT("半速播放") : TEXT("五分之一倍速")) : TEXT("正常速度"))));
    if (auto* Tip = Guide->GetWidgetFromName(TEXT("Row3")))
        if (auto* Text = Tip->GetVisual<UDreamText>())
            Text->SetText(FText::FromString(PC->IsFusion() ? TEXT("左键发射或拖动连发") : TEXT("左键点击，重新铺设单网")));
}

void AWebDemoHUD::ToggleGuide()
{
    if (Guide)
        Guide->SetVisibility(Guide->GetShown() ? EDreamWidgetVisibility::Collapsed : EDreamWidgetVisibility::Visible);
}
