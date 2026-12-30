// 每帧合成风、惯性和触摸产生的目标弯曲量，再用阻尼弹簧让毛簇跟随目标。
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
        float Palette = 0.0;
        float Radius = 28.0;
        float Pressure = 0.0;
    }
    Body = {
        float dt = clamp(Engine.DeltaTime,0.0,0.1);
        float Particles.Age;
        Particles.Age += dt;
        float t = Particles.Age;
        Particles.Color = float4(Particles.Color.xy,clamp(Palette,0.0,4.0)*0.25,1.0);
        Vector Particles.FurAxis;
        float3 n = Particles.FurAxis;
        float3 delta = Particles.Position - BrushCenter;
        // 接触法线与静止毛流不同。用接触切平面分离拨开、梳理和按压。
        float3 normal = BrushNormal*rsqrt(max(0.0001,dot(BrushNormal,BrushNormal)));
        float3 radial = delta-normal*dot(delta,normal);
        float3 drag = Stroke-normal*dot(Stroke,normal);
        float r = length(delta)/max(0.01,Radius);
        float press = saturate(Pressure);
        float mask = press*(1.0-smoothstep(.20,.96,r));
        // 静按时沿接触面向外拨毛，拖动时再叠加梳理方向。用它替代原毛流，避免逆向毛束横跨分缝。
        float3 outward = radial*rsqrt(.64+dot(radial,radial));
        float3 spread = outward + drag*.85;
        spread *= rsqrt(max(1.0,dot(spread,spread)));
        float rim = press*smoothstep(.21,.53,r)*(1.0-smoothstep(.53,1.0,r));

        // 沿局部风向传播，阵风附加细碎的毛尖扰动。
        float3 dir = Wind*rsqrt(max(0.0001,dot(Wind,Wind)));
        float wave = 4.6*t - dot(Particles.Position,dir)*0.075;
        float3 flutter = float3(cos(wave*1.7+t),sin(wave*1.9+t*1.3),cos(wave*1.5-t));
        // 用簇编号生成固定相位，让相邻毛簇错开摆动。
        float phase = frac(dot(Particles.Color.xy,float2(191.17,93.41)))*6.283185;
        float3 target = Wind*(0.68+0.32*sin(wave)) + flutter*(0.078*Gust) + sin(phase+7.0*t)*float3(0.008,0.004,0.012)*(1.0+Gust) + Inertia + float3(0,0,-0.055);
        // 风和惯性只保留垂直于静止毛流的分量，这里的 n 与接触法线用途不同。
        target -= n*dot(n,target);
        target *= rsqrt(1.0+dot(target,target));
        // 指腹中心减弱拨开幅度以免露底，边缘沿法线略微抬起。
        float core = 1.0-smoothstep(0.0,.16,r);
        target = lerp(target,spread*1.08 + normal*.31 - n,mask*(1.0-.52*core)) + rim*.19*normal;
        // 按压时逐渐减弱静止毛流，松手后恢复到 1。材质把这个权重读作 freedom。
        float4 rest = Particles.DynamicMaterialParameter1;
        float compression = press*(1.0-smoothstep(0.0,.82,r));
        rest.w = lerp(rest.w,1.0-compression,1.0-exp(-12.0*dt));
        Particles.DynamicMaterialParameter1 = rest;
        // Velocity 存储弯曲量的一阶导数；根位置始终固定，不调用 SolveForcesAndVelocity。
        float4 state = Particles.DynamicMaterialParameter;
        float3 v = Particles.Velocity;
        // 假定本帧目标不变，对偏差 x 求解欠阻尼弹簧方程 x'' + 15x' + 125x = 0。
        // 指数项控制衰减，正弦和余弦项决定回弹时的位移和速度。
        float3 x = state.xyz-target;
        float omega = sqrt(125.0-7.5*7.5);
        float decay = exp(-7.5*dt);
        float c = decay*cos(omega*dt);
        float s = decay*sin(omega*dt)/omega;
        Particles.Velocity = v*c - (7.5*v+125.0*x)*s;
        Particles.DynamicMaterialParameter = float4(target+x*c+(v+7.5*x)*s,state.w);
    }
}
