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
        // Replace the rest direction under the finger. An additive push alone
        // leaves the upstream locks crossing the parting on a combed cheek.
        float3 outward = radial*rsqrt(.64+dot(radial,radial));
        float3 spread = outward + drag*.85;
        spread *= rsqrt(max(1.0,dot(spread,spread)));
        float rim = press*smoothstep(.21,.53,r)*(1.0-smoothstep(.53,1.0,r));

        // 沿局部风向传播，阵风附加细碎的毛尖扰动。
        float3 dir = Wind*rsqrt(max(0.0001,dot(Wind,Wind)));
        float wave = 4.6*t - dot(Particles.Position,dir)*0.075;
        float3 flutter = float3(cos(wave*1.7+t),sin(wave*1.9+t*1.3),cos(wave*1.5-t));
        // Adjacent ribbons do not all flutter in phase.
        float phase = frac(dot(Particles.Color.xy,float2(191.17,93.41)))*6.283185;
        float3 target = Wind*(0.68+0.32*sin(wave)) + flutter*(0.078*Gust) + sin(phase+7.0*t)*float3(0.008,0.004,0.012)*(1.0+Gust) + Inertia + float3(0,0,-0.055);
        target -= n*dot(n,target);
        target *= rsqrt(1.0+dot(target,target));
        // The innermost tips buckle under the contact instead of leaving
        // a bald disk. The surrounding shafts take the full lateral push.
        float core = 1.0-smoothstep(0.0,.16,r);
        target = lerp(target,spread*1.08 + normal*.31 - n,mask*(1.0-.52*core)) + rim*.19*normal;
        // Seed initialises W to one. Relax the static groom at contact and
        // restore it progressively so the parting closes with the spring.
        float4 rest = Particles.DynamicMaterialParameter1;
        float compression = press*(1.0-smoothstep(0.0,.82,r));
        rest.w = lerp(rest.w,1.0-compression,1.0-exp(-12.0*dt));
        Particles.DynamicMaterialParameter1 = rest;
        // Velocity 存储弯曲量的一阶导数；根位置始终固定，不调用 SolveForcesAndVelocity。
        float4 state = Particles.DynamicMaterialParameter;
        float3 v = Particles.Velocity;
        // Exact damped spring with a constant target during this frame.
        // x'' + 15 x' + 125 x = 0, x = bend - target.
        float3 x = state.xyz-target;
        float omega = sqrt(125.0-7.5*7.5);
        float decay = exp(-7.5*dt);
        float c = decay*cos(omega*dt);
        float s = decay*sin(omega*dt)/omega;
        Particles.Velocity = v*c - (7.5*v+125.0*x)*s;
        Particles.DynamicMaterialParameter = float4(target+x*c+(v+7.5*x)*s,state.w);
    }
}
