Module(Name="GPUProceduralFur/Niagara/NM/FurBend", Root="Game")
{
    Settings = { Usage = ParticleUpdate; Category = "GPUProceduralFur"; }
    Inputs = {
        Vector Wind = (0.085,0.0,0.0);
        Vector BrushCenter = (0.0,41.0,0.0);
        Vector Stroke = (1.0,0.0,0.0);
        float Radius = 22.0;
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
        float mask = saturate(Pressure)*(1.0-smoothstep(0.0,max(0.01,Radius),length(delta)));
        float gust = 0.82+0.38*sin(t*2.4+Particles.Position.x*0.09)+0.16*sin(t*4.7+Particles.Position.z*0.14);
        float3 target = Wind*gust + float3(0,0,-0.055);
        target += mask*(Stroke + delta*rsqrt(4.0+dot(delta,delta)));
        target -= n*dot(n,target);
        target *= rsqrt(1.0+dot(target,target));
        target -= 0.54*mask*n;

        // Velocity 存储弯曲量的一阶导数；根位置始终固定，不调用 SolveForcesAndVelocity。
        float4 state = Particles.DynamicMaterialParameter;
        float3 v = Particles.Velocity;
        v += (125.0*(target-state.xyz)-15.0*v)*dt;
        Particles.Velocity = v;
        Particles.DynamicMaterialParameter = float4(state.xyz+v*dt,state.w);
    }
}
