Module(Name="Boids/Niagara/NM/BoidsMultiSchoolQuery", Root="Game")
{
    Settings = {
        Usage       = ParticleUpdate;
        Category    = "Boids";
        Description = "同群对齐与聚合、全体避让、按群巡游和归队。";
    }

    Inputs = {
        DI<NeighborGrid3D> GridIn;
        DI<ParticleRead>   AttributeReader;
        DI<RigidMeshCollisionQuery> Obstacles;
        float   In_ObstacleLookAhead = 0.0;
        float   In_ObstacleClearance = 95.0;
        Vector  In_GridCenter = (0.0, 0.0, 0.0);
        Vector  In_GridSize   = (4000.0, 4000.0, 4000.0);
        float   In_PerceptionRadius = 90.0;
        float   In_SeparationRadius = 32.0;
        float   In_WeightSeparation = 1.6;
        float   In_WeightAlignment  = 1.0;
        float   In_WeightCohesion   = 0.8;
        float   In_CruiseVerticalScale = 1.0;
        int     In_SchoolId = 0;
        Vector  In_SchoolRadial = (1.0, 0.0, 0.0);
        float   In_SchoolGuidance = 0.0;
        float   In_DepthAmplitude = 0.0;
        float   In_DepthPeriod = 40.0;
        float   In_SchoolAge = 0.0;
        float   In_MotionSeed = 0.0;
        Vector  In_SchoolOffset = (0.0, 0.0, 0.0);
        float   In_MaxSpeed         = 350.0;
        float   In_MinSpeed         = 120.0;
        float   In_MaxForce         = 800.0;
        float   In_MaxTurnRate      = 1.2;
        float   In_CollisionRadius  = 24.0;




        float   In_BlindZoneDot     = -0.5;
        float   In_BlindAttenuation = 0.15;



        Vector  In_AnchorPosition   = (0.0, 0.0, 0.0);

        int     In_BoundaryMode     = 0;
        float   In_BoundaryRadius   = 1500.0;
        float   In_BoundaryMargin   = 0.9;
        float   In_BoxShellStart    = 0.75;
        float   In_BoundaryForce    = 1200.0;
    }

    Body = {
        float Particles.SchoolObstacleInfluence = 0.0;

        float3 In_Position       = Particles.Position;
        float3 In_Velocity       = Particles.Velocity;


        float  In_DeltaTime      = min(Engine.DeltaTime, 0.0333);
        int    In_ExecutionIndex = ExecIndex();


        float3 SeparationAccum = float3(0.0, 0.0, 0.0);
        float3 AlignmentAccum  = float3(0.0, 0.0, 0.0);
        float3 CohesionAccum   = float3(0.0, 0.0, 0.0);
        float3 CollisionAccum  = float3(0.0, 0.0, 0.0);
        float  FlockWeight     = 0.0;   // 盲区过滤后的权重和: 对齐/聚合求平均用（正后方的邻居不计入）

        const float SeparationRadiusSq = In_SeparationRadius * In_SeparationRadius;

#if GPU_SIMULATION

        int3 NumCells;
        GridIn.GetNumCells(NumCells.x, NumCells.y, NumCells.z);

        int MaxNeighborsCount;
        GridIn.MaxNeighborsPerCell(MaxNeighborsCount);

        const float3 CellSize = In_GridSize / float3(NumCells.x, NumCells.y, NumCells.z);
        const float3 GridMin  = In_GridCenter - In_GridSize * 0.5;
        const float3 UnitPos  = (In_Position - GridMin) / CellSize;
        const int3   CellIndex = int3(floor(UnitPos));

        const float3 Heading = In_Velocity / max(length(In_Velocity), 0.0001);

        for(int x = -1; x <= 1; x++)
        {
            for(int y = -1; y <= 1; y++)
            {
                for(int z = -1; z <= 1; z++)
                {
                    const int3 CellIndexToCheck = CellIndex + int3(x, y, z);

                    if(CellIndexToCheck.x >= 0 && CellIndexToCheck.x < NumCells.x &&
                       CellIndexToCheck.y >= 0 && CellIndexToCheck.y < NumCells.y &&
                       CellIndexToCheck.z >= 0 && CellIndexToCheck.z < NumCells.z)
                    {
                        int cellLinear;
                        int entries;
                        GridIn.IndexToLinear(CellIndexToCheck.x, CellIndexToCheck.y, CellIndexToCheck.z, cellLinear);
                        GridIn.GetParticleNeighborCount(cellLinear, entries);
                        for(int i = 0; i < min(entries, MaxNeighborsCount); i++)
                        {
                            int NeighborLinearIndex;
                            GridIn.NeighborGridIndexToLinear(CellIndexToCheck.x, CellIndexToCheck.y, CellIndexToCheck.z, i, NeighborLinearIndex);

                            int NeighborIndex;
                            GridIn.GetParticleNeighbor(NeighborLinearIndex, NeighborIndex);

                            if(NeighborIndex == -1 || NeighborIndex == In_ExecutionIndex) continue;

                            float3 NeighborPosition;
                            bool bNeighborPositionValid;
                            AttributeReader.GetPositionByIndex<Attribute="Position">(NeighborIndex, bNeighborPositionValid, NeighborPosition);

                            if(!bNeighborPositionValid) continue;

                            const float3 DeltaPosition = NeighborPosition - In_Position;
                            const float SqrdDistance = dot(DeltaPosition, DeltaPosition);



                            if(In_CollisionRadius > 0.0 && SqrdDistance > 0.000001)
                            {
                                const float Distance = sqrt(SqrdDistance);

                                if(Distance < In_CollisionRadius)
                                {
                                    CollisionAccum += (-DeltaPosition / Distance)
                                                    * (In_CollisionRadius - Distance);
                                }
                            }



                            const float Distance = sqrt(SqrdDistance);
                            const float PerceptionWeight =
                                1.0 - smoothstep(In_PerceptionRadius * 0.75, In_PerceptionRadius, Distance);

                            if(PerceptionWeight <= 0.0) continue;

                            // 跨群也做近距离分离和硬碰撞；随后才筛选同群邻居。
                            if(SqrdDistance > 0.0001 && SqrdDistance < SeparationRadiusSq)
                            {
                                SeparationAccum += (-DeltaPosition / Distance)
                                                 * (1.0 - Distance / In_SeparationRadius)
                                                 * (In_SeparationRadius / max(Distance, 1.0))
                                                 * PerceptionWeight;
                            }
                            int neighborSchool;
                            bool hasSchool;
                            AttributeReader.GetIntByIndex<Attribute="SchoolId">(NeighborIndex, hasSchool, neighborSchool);
                            if(!hasSchool || neighborSchool != In_SchoolId) continue;



                            const float FlockAtten =
                                dot(DeltaPosition / max(Distance, 0.0001), Heading) > In_BlindZoneDot
                                    ? 1.0 : In_BlindAttenuation;

                            FlockWeight     += PerceptionWeight * FlockAtten;
                            CohesionAccum   += NeighborPosition * PerceptionWeight * FlockAtten;

                            float3 NeighborVelocity;
                            bool bNeighborVelocityValid;
                            AttributeReader.GetVectorByIndex<Attribute="Velocity">(NeighborIndex, bNeighborVelocityValid, NeighborVelocity);

                            if(bNeighborVelocityValid) AlignmentAccum += NeighborVelocity * PerceptionWeight * FlockAtten;
                        }
                    }
                }
            }
        }

#endif



        float3 CruiseDirection = float3(0.0, 0.0, 0.0);
        float3 SeparationDir = float3(0.0, 0.0, 0.0);
        float TargetSpeed = In_MaxSpeed;


        float3 NewVelocity = In_Velocity;

        const float SepLen = length(SeparationAccum);
        const float SepFade = saturate((SepLen - 0.05) / 0.45);
        SeparationDir = (SeparationAccum / max(SepLen, 0.0001))
                                   * SepFade * (1.0 + min(SepLen, 2.0));

        if(FlockWeight > 0.0001)
        {
            const float InvCount = 1.0 / FlockWeight;
            const float3 FlockCenter = CohesionAccum * InvCount;
            const float3 AverageVelocity = AlignmentAccum * InvCount;

            const float3 ToCenter = FlockCenter - In_Position;





            const float3 AlignmentDir  = AverageVelocity / max(length(AverageVelocity), 0.0001);
            const float3 CohesionDir   = ToCenter / max(length(ToCenter), 0.0001);

            CruiseDirection = AlignmentDir * In_WeightAlignment + CohesionDir * In_WeightCohesion;

            CruiseDirection.z *= saturate(In_CruiseVerticalScale);
        }

        if(In_SchoolGuidance > 0.0)
        {

            // 每群有独立的起点、航向和周期。出生纵深决定个体进入弯道的先后。
            float extent = max(1.0, 0.5 * min(In_GridSize.x, In_GridSize.y));
            float2 radial = In_SchoolRadial.xy;
            float2 along = float2(-radial.y, radial.x);
            float2 axes = extent * float2(0.50, 0.25);
            float omega = (0.60 + 0.04 * In_SchoolId) * In_MaxSpeed / axes.x;
            // 一次出生共用一个种子，再按群号派生节奏。群内共享变化，个体保留队形相位差。
            float3 randomPhase = 6.2831853 * frac(sin((In_SchoolId + 1.0 + 83.0 * In_MotionSeed)
                                * float3(12.9898, 78.233, 39.425)) * 43758.5453);
            float slotPhase = clamp(In_SchoolOffset.x / axes.x, -1.0, 1.0);
            float turnBeat = 0.52 * In_SchoolAge * omega + randomPhase.y;
            float phase = In_SchoolAge * omega + slotPhase + 0.36 * (sin(turnBeat) - sin(randomPhase.y));
            float turnRate = omega * (1.0 + 0.1872 * cos(turnBeat));
            float2 tangent = along * (axes.x * cos(phase)) - radial * (axes.y * sin(phase));
            float2 left = normalize(float2(-tangent.y, tangent.x));
            float2 route = radial * (0.56 * extent - axes.y * (1.0 - cos(phase)))
                         + along * (axes.x * sin(phase));
            float2 lateral = left * clamp(In_SchoolOffset.y, -0.55 * axes.y, 0.55 * axes.y);
            // 深度目标和垂直切向速度取自同一条曲线。各群错相，队内沿用前排领先的相位差。
            float depthRate = 6.2831853 * (0.82 + 0.36 * randomPhase.z / 6.2831853) / max(In_DepthPeriod, 1.0);
            float clockPhase = In_SchoolAge * depthRate + slotPhase;
            float slowBeat = 0.47 * clockPhase + randomPhase.y;
            float depthPhase = clockPhase + randomPhase.x + 0.85 * sin(slowBeat);
            float phaseRate = depthRate * (1.0 + 0.3995 * cos(slowBeat));
            float swellPhase = 0.31 * clockPhase + randomPhase.z;
            float swell = 0.86 + 0.14 * sin(swellPhase);
            float swellRate = 0.0434 * depthRate * cos(swellPhase);
            float halfHeight = (In_BoundaryMode == 0) ? In_BoundaryRadius
                             : 0.5 * In_GridSize.z * clamp(In_BoundaryMargin, 0.1, 1.0);
            float room = max(0.0, halfHeight * clamp(In_BoxShellStart, 0.05, 0.95) - abs(In_SchoolOffset.z));
            float amplitude = min(max(In_DepthAmplitude, 0.0), min(room, 0.65 * In_MaxSpeed / (1.45 * depthRate)));

            // 出生时从原有水层平滑起游，避免不同相位的鱼群突然追向远处的高度。
            float rampTime = max(1.0, 0.25 * max(In_DepthPeriod, 1.0));
            float u = saturate(In_SchoolAge / rampTime);
            float ramp = u * u * (3.0 - 2.0 * u);
            float rampRate = 6.0 * u * (1.0 - u) / rampTime;
            float depth = amplitude * ramp * swell * sin(depthPhase);
            float verticalSpeed = amplitude * ((rampRate * swell + ramp * swellRate) * sin(depthPhase)
                                + ramp * swell * phaseRate * cos(depthPhase));
            float3 offset = In_GridCenter - In_Position + float3(route + lateral, In_SchoolOffset.z + depth);
            float distanceToRoute = length(offset);
            float perception = max(In_PerceptionRadius, 1.0);
            float regroup = smoothstep(0.4 * perception, 2.0 * perception, distanceToRoute);

            float3 travel = float3(turnRate * tangent, verticalSpeed);
            float3 catchup = offset * (0.85 * regroup);
            catchup.z *= saturate(In_CruiseVerticalScale);
            float3 guide = travel + catchup;
            float guideSpeed = length(guide);
            float influence = saturate(In_SchoolGuidance) * lerp(0.62, 1.0, regroup);
            CruiseDirection = lerp(CruiseDirection, guide / max(guideSpeed, 0.0001)
                                   * max(1.0, In_WeightAlignment + In_WeightCohesion), influence);
            TargetSpeed = lerp(In_MaxSpeed, clamp(guideSpeed, In_MinSpeed, In_MaxSpeed), saturate(In_SchoolGuidance));
        }

        float3 SteerDirection = CruiseDirection + SeparationDir * In_WeightSeparation;
        float ObstacleInfluence = 0.0;
#if GPU_SIMULATION
        if (In_ObstacleLookAhead > 0.0)
        {
            // 沿当前速度预查，亦略微朝拟转向偏移，提前发现下一步会碰到的物体。
            float3 desired = SteerDirection / max(length(SteerDirection), 0.0001);
            float3 forward = In_Velocity / max(length(In_Velocity), 0.0001) + 0.3 * desired;
            forward /= max(length(forward), 0.0001);
            float clearance = max(In_ObstacleClearance, 12.0);
            float lookAhead = min(In_ObstacleLookAhead, 2.5 * max(length(In_Velocity), In_MinSpeed));
            float queryDt = max(In_DeltaTime, 0.0001);
            float3 obstacleNormal = float3(0.0, 0.0, 0.0);

            for (int probe = 0; probe <= 4; ++probe)
            {
                float fraction = 0.25 * probe;
                float3 probePosition = In_Position + forward * (lookAhead * fraction);
                float distance;
                float3 surface;
                float3 normal;
                float3 surfaceVelocity;
                Obstacles.GetClosestPoint(probePosition, queryDt, 1.0, distance, surface, normal, surfaceVelocity);
                float signedDistance = dot(probePosition - surface, normal);
                float approach = saturate(-3.0 * dot(forward, normal));
                float proximity = 1.0 - smoothstep(0.15 * clearance, clearance, signedDistance);
                float weight = proximity * approach * (1.0 - 0.5 * fraction);
                if (weight > ObstacleInfluence && dot(normal, normal) > 0.5)
                {
                    ObstacleInfluence = weight;
                    obstacleNormal = normal;
                }
            }

            if (ObstacleInfluence > 0.0)
            {
                // 擦边时保持切向速度。正对障碍时，以表面法线选定侧向，避免鱼停在墙前。
                float3 tangent = forward - obstacleNormal * dot(forward, obstacleNormal);
                if (dot(tangent, tangent) < 0.06)
                {
                    tangent = cross(obstacleNormal, float3(0.0, 0.0, 1.0));
                    if (dot(tangent, tangent) < 0.06) { tangent = cross(obstacleNormal, float3(0.0, 1.0, 0.0)); }
                }
                float3 detour = normalize(tangent) + 0.60 * obstacleNormal;
                SteerDirection = lerp(desired, normalize(detour), saturate(2.2 * ObstacleInfluence));
            }
        }
#endif
        Particles.SchoolObstacleInfluence = ObstacleInfluence;

        if(FlockWeight > 0.0001 || In_SchoolGuidance > 0.0 || SepFade > 0.0 || ObstacleInfluence > 0.0)
        {
            const float3 DesiredVelocity = SteerDirection / max(length(SteerDirection), 0.0001) * TargetSpeed;
            float3 SteeringForce = DesiredVelocity - In_Velocity;
            const float SteerMagnitude = length(SteeringForce);


            if(SteerMagnitude > In_MaxForce)
            {
                SteeringForce = SteeringForce / SteerMagnitude * In_MaxForce;
            }

            NewVelocity = In_Velocity + SteeringForce * In_DeltaTime;
        }




        const float SpeedFrom = length(In_Velocity);
        const float SpeedTo   = length(NewVelocity);

        if(SpeedFrom > 0.0001 && SpeedTo > 0.0001)
        {
            const float3 DirFrom = In_Velocity / SpeedFrom;
            const float3 DirTo   = NewVelocity / SpeedTo;
            const float  TurnAngle = acos(clamp(dot(DirFrom, DirTo), -1.0, 1.0));
            const float  MaxStep   = min(In_MaxTurnRate * In_DeltaTime, 3.141592);

            if(TurnAngle > MaxStep)
            {


                float3 TurnAxis = DirTo - DirFrom * dot(DirFrom, DirTo);
                if(length(TurnAxis) < 0.0001) { TurnAxis = cross(DirFrom, float3(0.0, 0.0, 1.0)); }
                if(length(TurnAxis) < 0.0001) { TurnAxis = cross(DirFrom, float3(0.0, 1.0, 0.0)); }

                TurnAxis = normalize(TurnAxis);
                NewVelocity = (DirFrom * cos(MaxStep) + TurnAxis * sin(MaxStep)) * SpeedTo;
            }
        }


















        const float3 BoundaryCenter = (In_BoundaryMode == 0) ? In_AnchorPosition : In_GridCenter;
        const float3 BoundaryExtent = (In_BoundaryMode == 0)
            ? float3(In_BoundaryRadius, In_BoundaryRadius, In_BoundaryRadius)
            : In_GridSize * 0.5 * clamp(In_BoundaryMargin, 0.1, 1.0);

        const float3 BoundaryOffset = In_Position - BoundaryCenter;
        const float3 UnitBoundary   = BoundaryOffset / max(BoundaryExtent, float3(0.0001, 0.0001, 0.0001));
        const float3 UnitAbs        = abs(UnitBoundary);

        const float ShellStart = clamp(In_BoxShellStart, 0.05, 0.95);
        const float ShellSpan  = max(1.0 - ShellStart, 0.0001);
        const float3 AxisT = clamp((UnitAbs - float3(ShellStart, ShellStart, ShellStart)) / ShellSpan,
                                   float3(0.0, 0.0, 0.0), float3(1.0, 1.0, 1.0));

        const float3 AxisPressure = AxisT * AxisT;

        const float BoundaryPressure = max(AxisPressure.x, max(AxisPressure.y, AxisPressure.z));

        const float3 Overshoot = max(UnitAbs - float3(1.0, 1.0, 1.0), float3(0.0, 0.0, 0.0));

        if(BoundaryPressure > 0.0001 && dot(BoundaryOffset, BoundaryOffset) > 0.0001)
        {
            const float3 DominantAxis = (UnitAbs.x >= UnitAbs.y && UnitAbs.x >= UnitAbs.z)
                ? float3(1.0, 0.0, 0.0)
                : ((UnitAbs.y >= UnitAbs.z) ? float3(0.0, 1.0, 0.0) : float3(0.0, 0.0, 1.0));


            const float3 BoundaryDir = -sign(BoundaryOffset) * DominantAxis;

            NewVelocity += (BoundaryDir * BoundaryPressure + (-sign(BoundaryOffset)) * Overshoot)
                         * In_BoundaryForce * In_DeltaTime;
        }



        const float Speed = length(NewVelocity);

        if(Speed > 0.0001)
        {
            const float ClampedSpeed = min(max(Speed, In_MinSpeed), In_MaxSpeed);
            NewVelocity = NewVelocity / Speed * ClampedSpeed;
        }





        if(In_CollisionRadius > 0.0)
        {
            const float CorrLen = length(CollisionAccum);

            if(CorrLen > 0.0001)
            {
                Particles.Position += CollisionAccum * (0.5 * min(1.0, In_CollisionRadius / CorrLen));
            }
        }

#if GPU_SIMULATION
        // 极近时处理已经发生的穿透，并去掉朝碰撞体内部的速度分量。
        if (In_ObstacleLookAhead > 0.0)
        {
            float distance;
            float3 surface;
            float3 normal;
            float3 surfaceVelocity;
            float3 position = Particles.Position;
            Obstacles.GetClosestPoint(position, max(In_DeltaTime, 0.0001), 1.0, distance, surface, normal, surfaceVelocity);
            float signedDistance = dot(position - surface, normal);
            if (dot(normal, normal) > 0.5 && signedDistance < 12.0)
            {
                Particles.Position += normal * (12.0 - signedDistance);
                NewVelocity -= normal * min(0.0, dot(NewVelocity - surfaceVelocity, normal));
            }
        }
#endif
        Particles.Velocity = NewVelocity;


    }
}
