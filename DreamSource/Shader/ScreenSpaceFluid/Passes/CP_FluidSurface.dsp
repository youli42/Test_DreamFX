#pragma pipeline(Order = 120, Requires = CustomStencil)

/// @group Mist   @sort 10   @slider 0 4   @desc Relative red dye injected per second.
uniform float InkRate = 1.2;
/// @group Mist   @sort 20   @slider 0.25 3   @desc Seconds for existing dye to lose half its density.
uniform float HalfLife = 1.05;
/// @group Mist   @sort 30   @slider 0 2   @desc Background refraction at full dye concentration.
uniform float Refraction = 0.8;
/// @group Model   @sort 40   @slider 0 6   @desc Directional surface blur in pixels at 1080p.
uniform float SurfaceBlur = 3.5;
/// @group Model   @sort 50   @slider 0 80   @desc Peak silhouette refraction in pixels at 1080p.
uniform float ContourShift = 40.0;

// xy = velocity in view heights/second. Dye.r = density, g = density times view depth (cm).
// Premultiplication prevents empty texels from pulling interpolated depth towards the camera.
buffer Flow : RG16F(Resolution = Render, History = true, Clear = 0);
buffer Ink : RG32F(Resolution = Render, History = true, Clear = 0);
buffer VisibleSource : R32F(Resolution = Render, Clear = 0);

hlsl
{
    // A visible mesh writes the same surface to scene depth and custom depth.
    // Reject marked fragments behind an unrelated foreground object.
    float ModelDepth(float2 uv)
    {
        float2 halfPixel = .5*View.ViewSizeAndInvSize.zw;
        float2 sceneUV = DreamPassSceneUV(clamp(uv,halfPixel,1-halfPixel));
        uint2 pixel = uint2(sceneUV * View.BufferSizeAndInvSize.xy);
        if (CalcSceneCustomStencil(pixel) != 173) return 0;
        float z = ConvertFromDeviceZ(SceneTexturesStruct.CustomDepthTexture.Load(int3(pixel,0)).r);
        return z <= CalcSceneDepth(sceneUV) + max(.35,z*.001) ? z : 0;
    }

    float2 WispCurrent(float2 p, float t)
    {
        // Perpendicular derivatives of three stream functions. Adjacent strands see
        // different velocities and stretch around the moving vortices.
        float a = p.x*15 + .56*t, b = p.y*15 - .48*t;
        float c = p.x*34 - .8*t, d = p.y*34 + .73*t;
        float e = p.x*62 + .67*t, f = p.y*62 + .45*t;
        return float2(.031,-.046) + .085*float2(sin(a)*cos(b),-cos(a)*sin(b))
             + .053*float2(sin(c)*cos(d),-cos(c)*sin(d))
             + .022*float2(sin(e)*cos(f),-cos(e)*sin(f));
    }

    float3 PreviousInkLocation(float2 uv, float z)
    {
        float2 ndc = uv * float2(2,-2) + float2(-1,1);
        float4 prev = mul(float4(ndc, ConvertToDeviceZ(z), 1)*z, View.ClipToPrevClip);
        return float3(prev.xy/max(prev.w,0.01)*float2(.5,-.5)+.5, prev.w);
    }
}

pass TransportVelocity : fullscreen
{
    Injection = BeforePostProcess;
    read OldFlow = Flow.Previous;
    write FlowOut = Flow;
    hlsl
    {
        float dt = clamp(DP_Time.y,0,.05);
        float aspect = View.ViewSizeAndInvSize.x * View.ViewSizeAndInvSize.w;
        float2 metric = float2(aspect,1);
        float2 here = DreamPassSample(OldFlow,UV).rg;
        float2 transported = DreamPassSample(OldFlow,saturate(UV-here*dt/metric)).rg;
        float2 target = WispCurrent(UV*metric,DP_Time.x);
        FlowOut = float4(lerp(transported,target,1-exp(-4*dt)),0,1);
    }
}

pass TransportDye : fullscreen
{
    Injection = BeforePostProcess;
    read OldInk = Ink.Previous;
    read CurrentFlow = Flow;
    write InkOut = Ink;
    write SourceOut = VisibleSource;
    param Rate = InkRate;
    param Lifetime = HalfLife;
    hlsl
    {
        float dt = clamp(DP_Time.y,0,.05);
        float2 metric = float2(View.ViewSizeAndInvSize.y * View.ViewSizeAndInvSize.z,1);
        float2 departure = UV - DreamPassSample(CurrentFlow,UV).rg * metric * dt;
        float sourceZ = ModelDepth(UV);
        SourceOut = float4(sourceZ,0,0,1);
        float2 local = DreamPassSample(OldInk,departure).rg;
        float guess = sourceZ>0 ? sourceZ : (local.x>0.001 ? local.y/local.x : 850);
        float3 prev = PreviousInkLocation(departure,guess);
        float2 dye = DreamPassSample(OldInk,saturate(prev.xy)).rg;
        if (any(prev.xy<0) || any(prev.xy>1) || prev.z<=0 || View.CameraCut>0) dye=0;
        // Transform the previous representative depth into this view near the traced point.
        dye.y = max(0,dye.y + (guess-prev.z)*dye.x);
        dye *= exp2(-dt/max(Lifetime,.1));
        if (dye.x<0.0008) dye=0;
        if (sourceZ>0)
        {
            float2 ndc = UV*float2(2,-2)+float2(-1,1);
            float2 ray = ndc/float2(View.ViewToClip[0][0],View.ViewToClip[1][1]);
            float3 wp = mul(float4(float3(ray,1)*sourceZ,1),View.ViewToTranslatedWorld).xyz
                      - DFHackToFloat(PrimaryView.PreViewTranslation);
            // Sparse emission lanes leave gaps between wisps, even on broad faces.
            float phase = dot(wp,float3(.047,.074,.108))
                        + 2.4*sin(dot(wp,float3(.019,-.027,.013))-DP_Time.x*.85);
            float stripe = pow(saturate(.5+.5*cos(phase-DP_Time.x*1.1)),9);
            float patches = .5+.5*sin(dot(wp,float3(-.037,.018,.044))+DP_Time.x*.71);
            float injection = Rate*dt*(.045 + 2.6*stripe*patches);
            if (dye.x>0 && abs(dye.y/dye.x-sourceZ)>65)
            {
                // Only one visible depth layer can occupy a simulation cell.
                if (sourceZ < dye.y/dye.x) dye=0;
                else injection=0;
            }
            dye += injection*float2(1,sourceZ);
        }
        InkOut = float4(dye,0,1);
    }
}

pass CompositeMist : fullscreen
{
    Injection = BeforePostProcess;
    read Backdrop = SceneColor;
    read Density = Ink;
    read Drift = Flow;
    write Result = SceneColor;
    param Bend = Refraction;
    param BlurWidth = SurfaceBlur;
    hlsl
    {
        float4 scene = DreamPassSample(Backdrop,UV);
        Result = scene;
        float2 ink = DreamPassSample(Density,UV).rg;
        if (ink.x>.001)
        {
            float z = ink.y/ink.x;
            float model = ModelDepth(UV);
            float sceneZ = CalcSceneDepth(DreamPassSceneUV(UV));
            // Allow near-coincident dye to sit on the source mesh, while a nearer
            // tagged mesh still hides a more distant trail.
            float visible = model>0 ? saturate((model-z+max(3,model*.012))*.4)
                                    : saturate((sceneZ-z)*.4);
            float veil = (1-exp(-ink.x*1.75))*visible;
            float2 metric = float2(View.ViewSizeAndInvSize.y*View.ViewSizeAndInvSize.z,1);
            float2 drift = DreamPassSample(Drift,UV).rg;
            float3 behind = scene.rgb;
            if (model>0)
            {
                // Keep the solid mesh's scene colour and silhouette. Blur along
                // the current using only samples on the same visible surface.
                float2 direction = drift / max(length(drift),.001);
                float2 stepUV = direction*metric*BlurWidth/1080 * veil;
                float total = 1;
                [unroll] for (int i=-2;i<=2;++i)
                {
                    if (i==0) continue;
                    float2 tap = saturate(UV+stepUV*i);
                    float tapZ = ModelDepth(tap);
                    if (tapZ<=0 || abs(tapZ-model)>max(1.5,model*.007)) continue;
                    float w = abs(i)==1 ? .75 : .35;
                    behind += w*DreamPassSample(Backdrop,tap).rgb;
                    total += w;
                }
                behind /= total;
                veil *= .24;
            }
            else
            {
                float2 warped = saturate(UV + drift*metric*veil*Bend*.16);
                if (CalcSceneDepth(DreamPassSceneUV(warped))<=z || ModelDepth(warped)>0) warped=UV;
                behind = DreamPassSample(Backdrop,warped).rgb;
            }
            float3 c = behind * exp2(-veil*float3(.6,3.6,3.2));
            c += View.PreExposure * veil * (float3(.20,.001,.007) +
                 float3(.37,.009,.010)*saturate(ink.x*.85));
            Result = float4(lerp(scene.rgb,c,DP_Weight),scene.a);
        }
    }
}

// Gather from either side of the visible stencil boundary. This changes the
// colour silhouette only; depth, shadows and collision retain the real shape.
pass RefractSilhouette : fullscreen
{
    Injection = BeforePostProcess;
    read LitMist = SceneColor;
    read TaggedZ = VisibleSource;
    read EdgeFlow = Flow;
    write WarpedColor = SceneColor;
    param Pixels1080 = ContourShift;

    hlsl
    {
        float4 base = DreamPassSample(LitMist,UV);
        WarpedColor = base;
        float2 size = float2(DP_ViewRect.zw-DP_ViewRect.xy);
        int2 end = int2(size)-1;
        float amp = clamp(Pixels1080,0,80)*size.y/1080 * DP_Weight;
        if (amp <= .01) return;

        int band = max(2,int(ceil(amp*2.4)));
        float centerZ = DreamPassLoad(TaggedZ,Pixel).r;
        bool inside = centerZ>0;
        int nearest = band;
        float edgeZ = centerZ;
        // Search only directions that bracket the silhouette. Work in view
        // pixels so an editor viewport inside a larger render target also works.
        [unroll] for (int i=0;i<4;++i)
        {
            int2 dir = i==0 ? int2(1,0) : i==1 ? int2(-1,0) : i==2 ? int2(0,1) : int2(0,-1);
            float farZ = DreamPassLoad(TaggedZ,clamp(Pixel+dir*band,0,end)).r;
            if ((farZ>0)==inside) continue;
            int lo=0, hi=band;
            [unroll] for (int j=0;j<5;++j)
            {
                int mid=(lo+hi)/2;
                float testZ=DreamPassLoad(TaggedZ,clamp(Pixel+dir*mid,0,end)).r;
                if ((testZ>0)==inside) lo=mid;
                else hi=mid;
            }
            if (hi<nearest)
            {
                nearest=hi;
                if (!inside) edgeZ=DreamPassLoad(TaggedZ,clamp(Pixel+dir*hi,0,end)).r;
            }
        }
        if (nearest>=band || edgeZ<=0) return;
        float sceneZ=CalcSceneDepth(DreamPassSceneUV(UV));
        float bias=max(1,edgeZ*.003);
        if (!inside && sceneZ+bias<edgeZ) return;

        float2 flow=DreamPassSample(EdgeFlow,UV).rg;
        float2 q=UV*size/size.y;
        float t=DP_Time.x;
        float yPhase=q.y*48 + 1.5*sin(q.x*13-t*.8) + 3*flow.y-t*2.2;
        float xPhase=q.x*38 + 1.3*cos(q.y*17+t*.6) + 3*flow.x+t*1.7;
        // Narrow crests separated by long, quiet stretches of straight edge.
        float2 wave=float2(sin(yPhase),cos(xPhase));
        wave *= abs(wave)*abs(wave);
        // Moving packets leave intact edges between bursts. A second, shorter
        // wave interrupts each peak without a frame-to-frame random jump.
        float packet=.5+.5*sin(q.y*15+q.x*9+t*1.3+sin(q.x*19-t*.7));
        float tear=smoothstep(.23,.74,packet);
        wave *= (.10+.90*tear)*(.78+.22*cos(2.8*yPhase-xPhase));
        float falloff=1-smoothstep(0,float(band),float(nearest-1));
        float2 at=clamp(UV+amp*falloff*wave*float2(1,.68)/size,.5/size,1-.5/size);
        float tapZ=DreamPassLoad(TaggedZ,clamp(int2(at*size),0,end)).r;
        if (tapZ<=0 && CalcSceneDepth(DreamPassSceneUV(at))+bias<edgeZ) return;
        WarpedColor=DreamPassSample(LitMist,at);
    }
}
