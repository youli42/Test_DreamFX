Module(Name="Boids/Niagara/NM/BoidsSpawnSchool", Root="Game")
{
    Settings = {
        Usage = ParticleSpawn;
        Category = "Boids";
        Description = "在沿世界 X 延伸的椭球体积内均匀出生，围绕共同的水平航向起游。";
    }

    Inputs = {
        Vector In_PositionSample = (0.5, 0.5, 0.5);
        Vector In_MotionSample = (0.5, 0.5, 0.5);
        float In_SpawnRadius = 600.0;
        float In_MinSpeed = 60.0;
        float In_MaxSpeed = 180.0;
    }

    Body = {
        float z = 2.0 * In_PositionSample.x - 1.0;
        float azimuth = 6.2831853 * In_PositionSample.y;
        float radial = sqrt(max(0.0, 1.0 - z*z));
        float3 direction = float3(radial * cos(azimuth), radial * sin(azimuth), z);
        float radius = pow(saturate(In_PositionSample.z), 1.0/3.0) * max(In_SpawnRadius, 0.0);
        Particles.Position += direction * radius * float3(1.0, 0.60, 0.35);

        float yaw = radians(lerp(-15.0, 15.0, In_MotionSample.x));
        float pitch = radians(lerp(-4.0, 4.0, In_MotionSample.y));
        float speed = lerp(In_MinSpeed, In_MaxSpeed, lerp(0.55, 0.8, In_MotionSample.z));
        Particles.Velocity = speed * float3(cos(yaw)*cos(pitch), sin(yaw)*cos(pitch), sin(pitch));
    }
}
