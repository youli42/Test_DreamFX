// 第二步出生：将已有椭球和初速度旋转到各自鱼群的出生坐标系。
Module(Name="Boids/Niagara/NM/BoidsAssignSchool", Root="Game")
{
    Settings = { Usage = ParticleSpawn; Category = "Boids"; }
    Inputs = {
        int SchoolCount = 5;
        Vector Center = (0.0, 0.0, 0.0);
        Vector GridSize = (3000.0, 3000.0, 3000.0);
    }
    Body = {
        int schools = clamp(SchoolCount, 1, 6);
        int spawnIndex = ExecIndex();
        int id = spawnIndex - (spawnIndex / schools) * schools;
        // 五群时每十五条先各分一条，再给两支大群各补五条。单次 burst 可精确控制数量。
        if (schools == 5)
        {
            int slot = spawnIndex - (spawnIndex / 15) * 15;
            id = slot < 5 ? slot : (slot < 10 ? 0 : 1);
        }
        int Particles.SchoolId = id;
        float angle = 6.2831853 * id / schools;
        float2 radial = float2(cos(angle), sin(angle));
        float2 along = float2(-radial.y, radial.x);
        float3 local = Particles.Position - Center;
        // 小群的椭球长、宽、高各为大群的约 55%，数量是大群的六分之一。
        if (schools == 5 && id >= 2) { local *= 0.5503212; }
        Vector Particles.SchoolOffset = local;
        Vector Particles.SchoolRadial = float3(radial, 0.0);
        float extent = 0.5 * min(GridSize.x, GridSize.y);
        float2 origin = radial * (0.56 * extent);
        Particles.Position = Center + float3(origin + along * local.x - radial * local.y, local.z);
        float3 v = Particles.Velocity;
        Particles.Velocity = float3(along * v.x - radial * v.y, v.z);
        float3 tint = 0.50 + 0.46 * cos(6.2831853 * (0.618034 * id + float3(0.52, 0.13, 0.0)));
        Particles.Color = float4(tint, 1.0);
    }
}
