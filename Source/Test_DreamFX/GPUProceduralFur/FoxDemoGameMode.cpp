// 把演示关卡的输入转换为绒狐动画。沿 PlayerTick、HandleDrag、Animate 可追踪一次抚摸。
#include "FoxDemoGameMode.h"
#include "Camera/CameraActor.h"
#include "Camera/CameraComponent.h"
#include "DreamUIBPLibrary.h"
#include "DreamUIWidgetGeometryLibrary.h"
#include "Event/DreamUIInputUser.h"
#include "Event/DreamBaseEventData.h"
#include "Core/DreamUserWidget.h"
#include "Core/Components/DreamRectBlock.h"
#include "Core/Components/DreamText.h"
#include "Event/DreamEventSystem.h"
#include "Interaction/UIButton.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "InputCoreTypes.h"
#include "Misc/CommandLine.h"
#include "NiagaraComponent.h"

// 让演示控制器直接管理镜头和交互，省去默认角色。
AFoxDemoGameMode::AFoxDemoGameMode()
{
    DefaultPawnClass = nullptr;
    PlayerControllerClass = AFoxDemoController::StaticClass();
}

// 关闭自动切换相机，保留演示关卡指定的视角。
AFoxDemoController::AFoxDemoController()
{
    bAutoManageActiveCameraTarget = false;
}

// 按标签找到相机、绒狐和拾取网格，初始化毛发与交互面板。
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
    ApplyCoat(true);
    CreatePanel();
    UE_LOG(LogTemp, Display, TEXT("FoxDemo ready: %s"), *GetWorld()->GetMapName());
}

// 切换工具时结束当前拖动并清空按压力度。
void AFoxDemoController::SetTool(ETool Next)
{
    Tool = Next;
    Drag = EDrag::None;
    bTouching = false;
    BrushPressure = PressRemaining = 0.f;
    bSyncParameters = true;
    RefreshPanel();
}

namespace
{
    // IDs from FoxPanel.dui in EAction order.
    const FName FoxKeys[] = { TEXT("Front"), TEXT("Ear"), TEXT("Face"), TEXT("Reset"),
        TEXT("Touch"), TEXT("Orbit"), TEXT("Wind"), TEXT("Blow"), TEXT("Options"),
        TEXT("Violet"), TEXT("Amber"), TEXT("Rose"), TEXT("Ice"), TEXT("Tangent"),
        TEXT("Light"), TEXT("Normal"), TEXT("Ultra") };
}

// 同步配色，需重建时按密度档重新生成毛簇。
void AFoxDemoController::ApplyCoat(bool Rebuild)
{
    Fox->SetVariableFloat(TEXT("User.Palette"), float(int32(Coat)-int32(EAction::Violet)));
    if (Rebuild)
    {
        // GuideCount 只在启动时决定生成数量，单独换色则可以保留当前弯曲状态。
        Fox->SetVariableInt(TEXT("User.GuideCount"), Quality == EAction::Light ? 5469 :
            Quality == EAction::Ultra ? 16384 : 8192);
        Fox->ReinitializeSystem();
        bSyncParameters = true;
    }
    RefreshPanel();
}

// 创建演示面板并取得交互控件。
void AFoxDemoController::CreatePanel()
{
    static_assert(UE_ARRAY_COUNT(FoxKeys) == int32(EAction::None));
    UClass* Screen = LoadClass<UDreamUserWidget>(nullptr,
        TEXT("/Game/GPUProceduralFur/UI/WBP_FoxPanel.WBP_FoxPanel_C"));
    if (Screen) Panel = Cast<UDreamUserWidget>(UDreamUIBPLibrary::AddWidgetOfClassToViewport(this, Screen));
    if (!Panel)
    {
        UE_LOG(LogTemp, Error, TEXT("FoxDemo: build WBP_FoxPanel using GPUProceduralFur/build.ps1"));
        return;
    }
    for (int32 Index = 0; Index < UE_ARRAY_COUNT(FoxKeys); ++Index)
    {
        UDreamWidget* Key = Panel->GetWidgetFromName(FoxKeys[Index]);
        UUIButton* Button = Key ? Key->GetComponent<UUIButton>() : nullptr;
        if (!Button)
        {
            UE_LOG(LogTemp, Error, TEXT("FoxDemo missing button %s"), *FoxKeys[Index].ToString());
            continue;
        }
        const EAction Action = EAction(Index);
        Button->GetOnClickEvent().AddWeakLambda(this, [this, Action]{ RunAction(Action); });
        Button->GetOnHoveredEvent().AddWeakLambda(this, [this, Action]{ Hovered = Action; RefreshPanel(); });
        Button->GetOnUnhoveredEvent().AddWeakLambda(this, [this, Action]{
            if (Hovered == Action) { Hovered = EAction::None; RefreshPanel(); }
        });
    }
    Ring = Panel->GetWidgetFromName(TEXT("ContactRing"));
    Dot = Panel->GetWidgetFromName(TEXT("ContactPoint"));
    for (int32 I = 0; I < 8; ++I)
    {
        const FName Id(*FString::Printf(TEXT("Breeze%d"), I));
        if (UDreamWidget* Node = Panel->GetWidgetFromName(Id)) Trail.Add(Node);
    }
    RefreshPanel();
}

// 根据触摸和划风状态更新光标与拖尾。
void AFoxDemoController::UpdatePointer(float Dt, bool Swiping)
{
    if (!Ring || !Dot || !Panel) return;
    if (!bTouching && !Swiping && TrailLife == 0 && !Ring->GetShown()) return;

    FVector2D Point = FVector2D::ZeroVector;
    using GeometryLib = UDreamUIWidgetGeometryLibrary;
    const bool Visible = Panel->GetShown() && (bTouching || Swiping) &&
        GeometryLib::AbsoluteToLocal(GeometryLib::GetWidgetGeometry(Panel), LastCursor, Point);
    Ring->SetShown(Visible && bTouching);
    Dot->SetShown(Visible && bTouching);
    if (Visible && bTouching)
    {
        Ring->SetAnchoredPosition(Point);
        Dot->SetAnchoredPosition(Point);
    }

    // Fade the wake where the swipe ended, even if the mouse has moved on.
    const bool Drawing = Visible && Swiping;
    const bool Fresh = TrailLife == 0;
    if (!Drawing && Fresh) return;
    TrailLife = Drawing ? 1.f : FMath::Max(0.f, TrailLife - Dt*6.f);
    if (Drawing) TrailHead = Point;
    FVector2D Target = TrailHead;
    const float Follow = 1.f - FMath::Exp(-52.f*Dt);
    for (int32 I = 0; I < Trail.Num(); ++I)
    {
        UDreamWidget* Mark = Trail[I];
        Mark->SetShown(TrailLife > 0);
        if (TrailLife == 0) continue;
        if (!Fresh && I > 0) Target = FMath::Lerp(Mark->GetAnchoredPosition(), Target, Follow);
        Mark->SetAnchoredPosition(Target);
        if (UDreamVisual* Visual = Mark->GetVisual()) Visual->SetAlpha(TrailLife*(1.f-.095f*I));
    }
}

// 让面板显示与当前工具、视角和外观选项一致。
void AFoxDemoController::RefreshPanel()
{
    if (!Panel) return;
    if (UDreamWidget* Choices = Panel->GetWidgetFromName(TEXT("Choices")))
        Choices->SetShown(bOptionsOpen);
    const EAction Mode = Tool == ETool::Touch ? EAction::Touch :
        Tool == ETool::Wind ? EAction::Wind : EAction::Orbit;
    for (int32 Index = 0; Index < UE_ARRAY_COUNT(FoxKeys); ++Index)
    {
        UDreamWidget* Node = Panel->GetWidgetFromName(FoxKeys[Index]);
        if (auto* Key = Node ? Node->GetVisual<UDreamRectBlock>() : nullptr)
        {
            const EAction Action = EAction(Index);
            const bool Selected = Action == Mode || Action == ActiveView || Action == Coat ||
                Action == Quality || (Action == EAction::Options && bOptionsOpen);
            Key->SetBodyColor(Selected ? FColor(115,78,184) : Action == Hovered ?
                FColor(90,72,136) : Action == EAction::Blow ? FColor(124,65,107) : FColor(48,39,84));
        }
    }
    UDreamWidget* Label = Panel->GetWidgetFromName(TEXT("Hint"));
    if (auto* Hint = Label ? Label->GetVisual<UDreamText>() : nullptr)
    {
        Hint->SetText(FText::FromString(Tool == ETool::Touch ? TEXT("按住绒毛轻抚，拖动空白处环绕") :
            Tool == ETool::Wind ? TEXT("在画面上划动，划得越快风越强") : TEXT("左键环绕，右键平移，滚轮缩放")));
    }
}

// 按动作编号执行镜头、工具、风力或外观操作。
void AFoxDemoController::RunAction(EAction Action)
{
    if (bCapture) UE_LOG(LogTemp, Display, TEXT("FoxDemo UI %s"), *FoxKeys[int32(Action)].ToString());
    switch (Action)
    {
    case EAction::Options:
        bOptionsOpen = !bOptionsOpen;
        RefreshPanel();
        break;
    case EAction::Violet:
    case EAction::Amber:
    case EAction::Rose:
    case EAction::Ice:
    case EAction::Tangent:
        Coat = Action;
        ApplyCoat(false);
        break;
    case EAction::Light:
    case EAction::Normal:
    case EAction::Ultra:
        if (Quality != Action)
        {
            Quality = Action;
            ApplyCoat(true);
        }
        break;
    case EAction::Touch: SetTool(ETool::Touch); break;
    case EAction::Orbit: SetTool(ETool::Orbit); break;
    case EAction::Wind: SetTool(ETool::Wind); break;
    case EAction::Blow:
        Blow(DemoCamera->GetActorRightVector()*(FMath::RandBool()?1.:-1.) + DemoCamera->GetActorUpVector()*.22, 1.6f);
        break;
    case EAction::Reset:
        Gust = EyeTime = 0;
        Offset = Speed = Tilt = TiltRate = Expression = FVector::ZeroVector;
        Coat = EAction::Violet;
        Quality = EAction::Normal;
        bOptionsOpen = false;
        ApplyCoat(true);
        SetTool(ETool::Touch);
        SetShot(1);
        break;
    case EAction::Front: SetShot(1); break;
    case EAction::Ear: SetShot(2); break;
    case EAction::Face: SetShot(3); break;
    default: break;
    }
}

// 在自动回放中模拟点击指定动作对应的按钮。
void AFoxDemoController::ReplayClick(EAction Action)
{
    UDreamWidget* Key = Panel ? Panel->GetWidgetFromName(FoxKeys[int32(Action)]) : nullptr;
    UDreamEventSystem* Events = UDreamEventSystem::GetDreamEventSystemInstance(this, 0);
    UDreamUIInputUser* User = Events ? Events->GetInputUser() : nullptr;
    if (!Key || !User)
    {
        UE_LOG(LogTemp, Error, TEXT("FoxDemo UI input unavailable"));
        return;
    }
    using GeometryLib = UDreamUIWidgetGeometryLibrary;
    const auto Geometry = GeometryLib::GetWidgetGeometry(Key);
    FVector2D Pixel;
    if (!GeometryLib::LocalToAbsolute(Geometry, GeometryLib::GetLocalSize(Geometry)*.5, Pixel))
    {
        UE_LOG(LogTemp, Error, TEXT("FoxDemo UI geometry unavailable"));
        return;
    }
    for (bool Down : {true,false})
        User->QueuePointerButton(0, FVector(Pixel,0), Down, EDreamUIMouseButtonType::Left, false);
}

// 设置镜头过渡的起点和目标构图。
void AFoxDemoController::SetShot(int32 Shot)
{
    Drag = EDrag::None;
    ActiveView = EAction(Shot-1);
    RefreshPanel();
    FromView = View;
    ToView = FView{};
    if (Shot == 2) ToView = {FVector(36,1,36), .19f, .17f, 96.f};
    if (Shot == 3) ToView = {FVector(-2,21,-3), .085f, .01f, 94.f};

    ToView.Yaw = View.Yaw + FMath::FindDeltaAngleRadians(View.Yaw, ToView.Yaw);
    Zoom = ToView.Radius;
    BlendTime = 0;
}

// 根据镜头过渡、缩放和画面宽高比更新相机。
void AFoxDemoController::UpdateView(float Dt, float Aspect)
{
    if (BlendTime < 1)
    {
        BlendTime = FMath::Min(1.f, BlendTime + Dt / .48f);
        const float Alpha = FMath::SmoothStep(0.f, 1.f, BlendTime);
        View.Focus = FMath::Lerp(FromView.Focus, ToView.Focus, Alpha);
        View.Yaw = FMath::Lerp(FromView.Yaw, ToView.Yaw, Alpha);
        View.Pitch = FMath::Lerp(FromView.Pitch, ToView.Pitch, Alpha);
        View.Radius = FMath::Lerp(FromView.Radius, Zoom, Alpha);
    }
    else View.Radius = FMath::Lerp(View.Radius, Zoom, 1.f-FMath::Exp(-14.f*Dt));

    DemoCamera->GetCameraComponent()->SetAspectRatio(Aspect);
    DemoCamera->GetCameraComponent()->SetFieldOfView(FMath::RadiansToDegrees(
        2.f * FMath::Atan(.38f * FMath::Max(1.25f, Aspect))));
    const FVector Arm = FVector(FMath::Sin(View.Yaw)*FMath::Cos(View.Pitch),
        FMath::Cos(View.Yaw)*FMath::Cos(View.Pitch), FMath::Sin(View.Pitch))*View.Radius;
    // Keep the camera outside the coat even when orbiting a panned close-up.
    const FVector Relative = View.Focus + Arm - Offset;
    const FVector SafeEye = Offset + Relative.GetClampedToSize(78., 500.);
    DemoCamera->SetActorLocationAndRotation(Origin + SafeEye, (View.Focus - SafeEye).Rotation());
}

// 按给定方向和强度更新阵风。
void AFoxDemoController::Blow(const FVector& Direction, float Strength)
{
    WindDir = Direction.GetSafeNormal();
    Gust = FMath::Min(2.6f, FMath::Max(Gust, .85f) + Strength);
    EyeTarget = Gust > 1.65f ? FVector(0,0,1) : FVector(0,1,0);
    EyeTime = .85f;
}

// 根据按下时的命中情况选择拖动动作，把抚摸转换成毛簇可用的局部参数。
void AFoxDemoController::HandleDrag(FVector2D Cursor, bool Left, bool Right, bool Pressed,
    bool Shift, float Dt, float Height)
{
    if (Drag == EDrag::Pan ? !Right : !Left) Drag = EDrag::None;
    const bool Start = Pressed && Drag == EDrag::None;
    const FVector2D Delta = Start ? FVector2D::ZeroVector : (Cursor-LastCursor)*(900.f/Height);
    LastCursor = Cursor;
    const FVector Across = DemoCamera->GetActorRightVector();
    const FVector Motion = Across*Delta.X - DemoCamera->GetActorUpVector()*Delta.Y;

    FHitResult Hit;
    FVector Ray, Dir;
    const bool Pick = Drag == EDrag::Pet || (Start && Left && (Shift || Tool == ETool::Touch));
    const bool Contact = Pick && DeprojectScreenPositionToWorld(Cursor.X, Cursor.Y, Ray, Dir)
        && GetWorld()->LineTraceSingleByChannel(Hit, Ray, Ray+Dir*700, ECC_Visibility,
            FCollisionQueryParams(SCENE_QUERY_STAT(FoxBrush), true)) && Hit.GetActor() == TraceMesh;
    // A stroke can lose contact and reconnect, but cannot turn into an orbit mid-drag.
    if (Start)
    {
        if (Right) Drag = EDrag::Pan;
        else if (Left) Drag = Contact ? EDrag::Pet :
            (Tool == ETool::Wind && !Shift ? EDrag::Swipe : EDrag::Rotate);
        if (Drag != EDrag::None && BlendTime < 1) { BlendTime = 1; Zoom = View.Radius; }
    }
    if ((Drag == EDrag::Rotate || Drag == EDrag::Pan) && !Delta.IsNearlyZero() && ActiveView != EAction::None)
    {
        ActiveView = EAction::None;
        RefreshPanel();
    }
    FVector Push = FVector::ZeroVector;
    const float Pixels = Delta.Size() / (60.f*Dt);
    if (Drag == EDrag::Rotate)
    {
        View.Yaw -= Delta.X*.005;
        View.Pitch = FMath::Clamp(View.Pitch + float(Delta.Y)*.005f, -.48f, 1.25f);
    }
    else if (Drag == EDrag::Pan)
        View.Focus = (View.Focus - Motion*(View.Radius*.00085)).GetClampedToMaxSize(70.);
    else if (Drag == EDrag::Swipe && Pixels > 1.5f)
    {
        // A slow, long stroke stays gentle. Fast flicks can reach the gust limit.
        const float Limit = FMath::Clamp(.75f + .115f*Pixels, .85f, 2.6f);
        const float Boost = FMath::Max(0.f, Limit-FMath::Max(.85f,Gust))*(1.f-FMath::Exp(-19.f*Dt));
        Blow(Motion, Boost);
    }
    else if (Drag == EDrag::Pet && Contact)
    {
        const FTransform& Local = Fox->GetComponentTransform();
        // 命中点要扣除头部平移，法线只需逆旋转，两者都要和 Guides 的局部空间一致。
        const FVector Touch = Local.InverseTransformPosition(Hit.ImpactPoint);
        const FVector Normal = Local.InverseTransformVectorNoScale(Hit.ImpactNormal);
        // 从脸颊跳到耳朵时丢弃突变位移。光标静止时只按压，避免头部悬浮被误判为梳毛。
        const FVector Travel = Touch - PreviousTouch;
        const bool Continuous = bTouching && Travel.SizeSquared() < 28.*28.;
        const FVector Velocity = !Continuous || Pixels < .10f ? FVector::ZeroVector :
            FVector::VectorPlaneProject(Travel, Normal)*(.011/Dt);
        SmoothedStroke = Continuous ? FMath::Lerp(SmoothedStroke,
            Velocity.GetClampedToMaxSize(1.), 1.f-FMath::Exp(-31.f*Dt)) : FVector::ZeroVector;
        const FVector Stroke = FVector::VectorPlaneProject(SmoothedStroke, Normal);
        Fox->SetVariableVec3(TEXT("User.BrushCenter"), Touch);
        Fox->SetVariableVec3(TEXT("User.BrushNormal"), Normal);
        Fox->SetVariableVec3(TEXT("User.Stroke"), Stroke);
        Push = -Hit.ImpactNormal*3.4 + Local.TransformVectorNoScale(Stroke)*5.5;
        if (!bTouching || Pixels > .35f)
        {
            EyeTarget = Pixels > 8.f ? FVector(0,1,0) : FVector(1,0,0);
            EyeTime = .85f;
        }
        PreviousTouch = Touch;
    }
    const bool Touching = Drag == EDrag::Pet && Contact;
    // 松手后保留最后的接触区域，先补足最短按压时间再衰减，让轻点也能压动毛簇。
    const float PreviousPressure = BrushPressure;
    if (Touching)
    {
        if (!bTouching) PressRemaining = .18f;
        BrushPressure = 1.f;
    }
    else if (BrushPressure > 0.f)
    {
        BrushPressure *= FMath::Exp(-FMath::Max(0.f, Dt - PressRemaining) / .30f);
        if (BrushPressure < .035f) BrushPressure = 0.f;
    }
    PressRemaining = FMath::Max(0.f, PressRemaining - Dt);
    if (bSyncParameters)
        Fox->SetVariableFloat(TEXT("User.Radius"), 35.f);
    if (bSyncParameters || BrushPressure != PreviousPressure)
        Fox->SetVariableFloat(TEXT("User.Pressure"), BrushPressure);
    bTouching = Touching;
    UpdatePointer(Dt, Drag == EDrag::Swipe && Pixels > 1.5f);
    Animate(Dt, Push);
}

// 推进头部回弹并同步拾取网格，再把表情、惯性和风力传给 Niagara。
void AFoxDemoController::Animate(float Dt, FVector Push)
{
    const bool UpdateWind = bSyncParameters || Gust > 0.f;
    Gust *= FMath::Exp(-1.55f*Dt);
    if (Gust < .0001f) Gust = 0.f;
    Push += WindDir*(4.5f*Gust);
    // 把头部弹簧拆成不超过 1/120 秒的小步积分，降低低帧率时的数值误差。
    const float Duration = FMath::Min(.1f, Dt);
    const int32 Steps = FMath::Max(1, FMath::CeilToInt(Duration*120.f));
    const float Step = Duration/Steps;
    const FVector Lean(Push.Y,-Push.X,Push.X*.3);
    for (int32 I = 0; I < Steps; ++I)
    {
        Speed += ((Push-Offset)*28. - Speed*6.2)*Step;
        Offset += Speed*Step;
        TiltRate += ((Lean-Tilt)*24. - TiltRate*5.8)*Step;
        Tilt += TiltRate*Step;
    }
    const FVector Center = Origin + Offset + FVector(0,0,1.6*FMath::Sin(Elapsed*1.85f));
    Fox->GetOwner()->SetActorLocationAndRotation(Center, FRotator(Tilt.Y,Tilt.Z,Tilt.X));
    const FTransform& Local = Fox->GetComponentTransform();
    TraceMesh->SetActorTransform(Local);
    // Always send the final resting value before suspending a parameter's updates.
    EyeTime = FMath::Max(0.f, EyeTime-Dt);
    const FVector Goal = EyeTime > 0 ? EyeTarget : FVector::ZeroVector;
    if (bSyncParameters || Expression != Goal)
    {
        Expression = FMath::Lerp(Expression, Goal, 1.f-FMath::Exp(-14.f*Dt));
        if (Expression.Equals(Goal, .0001)) Expression = Goal;
        Fox->SetVariableVec3(TEXT("User.Expression"), Expression);
    }
    // 把头部速度反向缩放到局部空间，让毛尖相对头部运动略有滞后。
    FVector Inertia = Local.InverseTransformVectorNoScale(Speed)*-.008;
    if (Inertia.IsNearlyZero(.0001)) Inertia = FVector::ZeroVector;
    if (bSyncParameters || Inertia != LastInertia)
    {
        Fox->SetVariableVec3(TEXT("User.Inertia"), Inertia);
        LastInertia = Inertia;
    }
    if (UpdateWind)
    {
        Fox->SetVariableVec3(TEXT("User.Wind"), FVector(.085,0,0) + Local.InverseTransformVectorNoScale(WindDir)*(.6*Gust));
        Fox->SetVariableFloat(TEXT("User.Gust"), Gust);
    }
    bSyncParameters = false;
}

// 每帧处理实时输入或自动回放，驱动镜头和绒狐交互。
void AFoxDemoController::PlayerTick(float DeltaSeconds)
{
    Super::PlayerTick(DeltaSeconds);
    if (!IsValid(DemoCamera) || !IsValid(Fox) || !IsValid(TraceMesh) || DeltaSeconds <= 0) return;
    int32 W, H;
    GetViewportSize(W,H);
    if (W <= 0 || H <= 0) return;
    const float Before = Elapsed;
    Elapsed += DeltaSeconds;
    bool Left = false, Right = false, Pressed = false, Shift = false;
    FVector2D Cursor = LastCursor;
    if (bCapture)
    {
        auto Crossed = [&](float T){ return Before < T && Elapsed >= T; };
        if (Crossed(1)) ReplayClick(EAction::Orbit);
        if (Crossed(1.5f)) ReplayClick(EAction::Blow);
        if (Crossed(2.5f)) ReplayClick(EAction::Reset);
        if (Crossed(10)) ReplayClick(EAction::Wind);
        if (Crossed(12)) ReplayClick(EAction::Touch);
        if (Crossed(15)) ReplayClick(EAction::Ear);
        if (Crossed(17)) ReplayClick(EAction::Face);
        if (Crossed(19)) ReplayClick(EAction::Front);
        if (Crossed(20)) ReplayClick(EAction::Options);
        if (Crossed(20.5f)) ReplayClick(EAction::Amber);
        if (Crossed(21)) ReplayClick(EAction::Ultra);
        if (Crossed(23)) ReplayClick(EAction::Rose);
        if (Crossed(24.5f)) ReplayClick(EAction::Light);
        if (Crossed(25)) ReplayClick(EAction::Ice);
        if (Crossed(27)) ReplayClick(EAction::Tangent);
        if (Crossed(29)) ReplayClick(EAction::Violet);
        if (Crossed(29.5f)) ReplayClick(EAction::Normal);
        if (Crossed(30)) ReplayClick(EAction::Options);
        // DreamGUI dispatches queued clicks after the controller tick.
        const bool Swipe = Elapsed >= 10.15f && Elapsed < 10.75f;
        const bool Orbiting = Elapsed >= 12.15f && Elapsed < 14.3f;
        const bool Hold = Elapsed >= 5.4f && Elapsed < 6.65f;
        Left = Hold || (Elapsed >= 7 && Elapsed < 9.6f) || Swipe || Orbiting;
        Pressed = Crossed(5.4f) || Crossed(7) || Crossed(10.15f) || Crossed(12.15f);
        Cursor = Hold ? FVector2D(W*.55, H*.46) :
            Orbiting ? FVector2D(W*.13 + H*.14*FMath::Min(1.f, Elapsed-12.15f), H*.5) :
            Swipe ? FVector2D(W*(.2+.86*(Elapsed-10.15f)), H*.5) :
            FVector2D(W*(.54+.043*FMath::Sin((Elapsed-9)*2)), H*.46);
    }
    else
    {
        if (WasInputKeyJustPressed(EKeys::I)) RunAction(EAction::Options);
        if (Panel && WasInputKeyJustPressed(EKeys::H))
            Panel->SetVisibility(Panel->GetShown() ? EDreamWidgetVisibility::Collapsed : EDreamWidgetVisibility::Visible);
        if (WasInputKeyJustPressed(EKeys::T)) SetTool(Tool == ETool::Touch ? ETool::Orbit : ETool::Touch);
        if (WasInputKeyJustPressed(EKeys::W)) SetTool(Tool == ETool::Wind ? ETool::Orbit : ETool::Wind);
        if (WasInputKeyJustPressed(EKeys::B)) RunAction(EAction::Blow);
        if (WasInputKeyJustPressed(EKeys::One)) RunAction(EAction::Front);
        if (WasInputKeyJustPressed(EKeys::Two)) RunAction(EAction::Ear);
        if (WasInputKeyJustPressed(EKeys::Three)) RunAction(EAction::Face);
        if (WasInputKeyJustPressed(EKeys::Home) || WasInputKeyJustPressed(EKeys::R)) RunAction(EAction::Reset);
        UDreamEventSystem* Events = UDreamEventSystem::GetDreamEventSystemInstance(this, 0);
        const bool OverUI = Events && Events->IsPointerOverUIByPointerID();
        const int32 Wheel = int32(WasInputKeyJustPressed(EKeys::MouseScrollDown)) -
            int32(WasInputKeyJustPressed(EKeys::MouseScrollUp));
        if (Wheel && !OverUI)
        {
            if (BlendTime < 1) { BlendTime = 1; Zoom = View.Radius; }
            Zoom = FMath::Clamp(Zoom*(1.f+.1f*Wheel), 80.f, 380.f);
        }
        float X, Y;
        if ((!OverUI || Drag != EDrag::None) && GetMousePosition(X,Y))
        {
            Cursor = FVector2D(X,Y);
            Left = IsInputKeyDown(EKeys::LeftMouseButton);
            Right = IsInputKeyDown(EKeys::RightMouseButton);
            Pressed = WasInputKeyJustPressed(EKeys::LeftMouseButton) || WasInputKeyJustPressed(EKeys::RightMouseButton);
            Shift = IsInputKeyDown(EKeys::LeftShift) || IsInputKeyDown(EKeys::RightShift);
        }
    }
    HandleDrag(Cursor, Left, Right, Pressed, Shift, DeltaSeconds, H);
    UpdateView(DeltaSeconds, float(W)/H);
}
