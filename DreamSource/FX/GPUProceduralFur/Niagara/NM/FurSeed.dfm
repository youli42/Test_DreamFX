Module(Name="GPUProceduralFur/Niagara/NM/FurSeed", Root="Game")
{
    Settings = { Usage = ParticleSpawn; Category = "GPUProceduralFur"; }
    Inputs = {
        int Count = 5469;
        DI<Texture> Groom;
    }
    Body = {
        // 每个粒子对应一簇。前 18 行分别存中心位置的高低字节和静止毛流。
        int index = ExecIndex();
        int i = index - (index/5469)*5469;
        int x = i - (i/1024)*1024;
        int y = i / 1024;
        float4 hi;
        float4 lo;
        float4 dir;
        Groom.LoadTexture2D(x,y,0,hi);
        Groom.LoadTexture2D(x,y+6,0,lo);
        Groom.LoadTexture2D(x,y+12,0,dir);
        float3 center = (hi.xyz*256.0+lo.xyz)*(255.0/400.0)-80.0;
        Particles.Position = center;
        // Pass the decoded local origin once per patch instead of two loads per vertex.
        Vector4 Particles.DynamicMaterialParameter1 = float4(center,1.0);
        Vector Particles.FurAxis = normalize(dir.xyz*2.0-1.0);
        Particles.Scale = float3(1,1,1);
        // 两个归一化字节传簇编号，避免低精度颜色通道丢失整数位。
        Particles.Color = float4(float(index-(index/256)*256)/255.0,float(index/256)/255.0,0,1);
        float width = pow(5469.0/max(1.0,float(Count)),0.52);
        Particles.DynamicMaterialParameter = float4(0,0,0,width);
        float Particles.Age = 0.0;
        Particles.Velocity = float3(0,0,0);
    }
}
