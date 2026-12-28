Module(Name="GPUProceduralFur/Niagara/NM/FurBend", Root="Game")
{
    Settings = { Usage = ParticleUpdate; Category = "GPUProceduralFur"; }
    Inputs = {
        Vector Wind = (0.085,0.0,0.0);
        Vector BrushCenter = (0.0,41.0,0.0);
        Vector Stroke = (1.0,0.0,0.0);
        Vector BrushNormal = (0.0,1.0,0.0);
        Vector Inertia = (0.0,0.0,0.0);
        float Gust = 0.0;
        float Radius = 28.0;
        float Pressure = 0.0;
    }
    Body = {
        float dt = clamp(Engine.DeltaTime,0.0,0.033333);
        float Particles.Age;
        Particles.Age += dt;
        float t = Particles.Age;
        Vector Particles.FurAxis;
        float3 n = Particles.FurAxis;
        float3 delta = Particles.Position - BrushCenter;
        // 接触法线与静止毛流不同。用接触切平面分离拨开、梳理和按压。
        float3 normal = BrushNormal*rsqrt(max(0.0001,dot(BrushNormal,BrushNormal)));
        float3 radial = delta-normal*dot(delta,normal);
        float3 drag = Stroke-normal*dot(Stroke,normal);
        float mask = saturate(Pressure)*(1.0-smoothstep(0.0,max(0.01,Radius),length(delta)));
        float3 brush = radial*rsqrt(4.0+dot(radial,radial))*0.88 + drag*1.18;

        // 沿局部风向传播，阵风附加细碎的毛尖扰动。
        float3 dir = Wind*rsqrt(max(0.0001,dot(Wind,Wind)));
        float wave = 4.6*t - dot(Particles.Position,dir)*0.075;
        float3 flutter = float3(cos(wave*1.7+t),sin(wave*1.9+t*1.3),cos(wave*1.5-t));
        float3 target = Wind*(0.68+0.32*sin(wave)) + flutter*(0.078*Gust) + Inertia + float3(0,0,-0.055);
        target -= n*dot(n,target);
        target += mask*brush;
        target *= rsqrt(1.0+dot(target,target));
        target -= 0.48*mask*normal;
        // Velocity 存储弯曲量的一阶导数；根位置始终固定，不调用 SolveForcesAndVelocity。
        float4 state = Particles.DynamicMaterialParameter;
        float3 v = Particles.Velocity;
        v += (125.0*(target-state.xyz)-15.0*v)*dt;
        Particles.Velocity = v;
        Particles.DynamicMaterialParameter = float4(state.xyz+v*dt,state.w);
    }
}
