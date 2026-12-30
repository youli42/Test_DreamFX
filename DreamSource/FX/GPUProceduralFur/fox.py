# 生成绒狐源模型。先构造头部表面，再撒毛根、梳理毛流，最后保存可供 bake_fox.py 读取的曲线。
"""Blender 5.2, run in background with --factory-startup. Rebuilds only the fox source assets."""
from pathlib import Path
import bpy
import numpy as np
from mathutils import Vector

root = Path(__file__).resolve().parents[3]
out = root / "RawContent" / "GPUProceduralFur"
out.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
scene = bpy.context.scene
rng = np.random.default_rng(1207)


# 创建场景集合，按用途组织模型和预览对象。
def group(name):
    c = bpy.data.collections.new(name)
    scene.collection.children.link(c)
    return c


body = group("01 | Fox - export meshes")
fur = group("02 | Groom - editable curves")
studio = group("03 | Studio")
clip = lambda x: np.clip(x, 0, 1)


# 将区间内的值平滑映射到 0～1，交换端点即可反转遮罩。
def smooth(a, b, x):
    k = clip((x-a)/(b-a))
    return k*k*(3-2*k)


# 在半径 r 内平滑合并两个距离场，避免脸颊等交界处出现硬缝。
def union(a, b, r):
    return np.minimum(a,b) - (r-np.minimum(r,abs(a-b)))**2/(4*r)


# 用椭球隐式函数和梯度估算到表面的有符号距离。
def egg(x,y,z,a,b,c):
    q = np.sqrt((x/a)**2+(y/b)**2+(z/c)**2)
    grad = np.sqrt((x/a**2)**2+(y/b**2)**2+(z/c**2)**2)
    return (q-1)*np.where(q < 0.01, np.minimum(a,c), q/np.maximum(grad,1e-7))


# 在向外倾斜的耳朵坐标系中挖出耳窝，返回距离场和分区所需的局部量。
def ear(x,y,z):
    dx, dz = abs(x)-.44, z-.36
    u = .79*dx-.613*dz
    h = .613*dx+.79*dz
    v = -y+.04-.06*h
    k = clip((h+.08)/.98)
    w = .51*(1-.44*k**1.15)
    shell = egg(u,v-.065*u*u/(w*w+.12),h-.20,w,.22*(1-.38*k),.70)
    cavity = egg(u+.01,v-.165,h-.32,.265*(1-.34*clip((h-.05)/.68)),.17,.29)
    return -union(-shell,cavity,.075), u,h,v,w


# 把头骨、脸颊、下巴、眉部和双耳合并成完整的头部距离场。
def field(x,y,z):
    cranium = egg(x,y,z+.05,.96,.78,.64)
    cheeks = egg(abs(x)-.56,y+.08,z+.22,.59,.56,.43)
    chin = egg(x,y+.06,z+.37,.83,.62,.31)
    brow = egg(x,y+.28,z+.05,.58,.48,.45)
    head = union(union(union(cranium,cheeks,.25),chin,.23),brow,.27)
    return union(head,ear(x,y,z)[0],.16)


# 批量归一化向量，保留方向并消除长度差异。
def unit(a):
    return a/np.maximum(1e-8,np.linalg.norm(a,axis=-1,keepdims=True))


# 用 Surface Nets 提取头模，在跨过零等值面的体素中取边交点的均值作为顶点。
def sculpt():
    spacing = .032
    origin = np.array([-41,-30,-26])*spacing
    xyz = np.ogrid[:83,:61,:68]
    s = field(*(origin[i]+xyz[i]*spacing for i in range(3)))
    shape = tuple(np.array(s.shape)-1)
    accum = np.zeros((*shape,3))
    count = np.zeros(shape,dtype=int)
    quads = []
    axes = np.eye(3,dtype=int)
    for i in range(3):
        a,b = axes[(i+1)%3], axes[(i+2)%3]
        left,right = np.moveaxis(s,i,0)[:-1],np.moveaxis(s,i,0)[1:]
        p = np.argwhere(np.moveaxis((left<0)!=(right<0),0,i))
        d = s[tuple(p.T)]
        t = d/(d-s[tuple((p+axes[i]).T)])
        crossing = p + t[:,None]*axes[i]
        rings = np.stack([p,p-a,p-a-b,p-b],axis=1)
        rings[d>0] = rings[d>0,::-1]
        for offset in (0,a,b,a+b):
            idx = tuple((p-offset).T)
            accum[idx] += crossing
            count[idx] += 1
        quads.append(rings)
    active = count>0
    ids = np.full(shape,-1)
    ids[active] = np.arange(active.sum())
    vertices = origin+spacing*accum[active]/count[active,None]
    faces = ids[tuple(np.concatenate(quads).transpose(2,0,1))]
    assert faces.min() >= 0
    return vertices,faces


# 计算奶白区、粉耳区和眼周的权重，用于控制毛色和毛长。
def masks(p):
    x,y,z = p.T
    _,u,h,v,w = ear(x,y,z)
    f = .021*np.sin(18*x+5*y)*np.cos(22*z+11*y)+.013*np.sin(37*y-12*x)
    inside = np.hypot((u+.01)/(.266-.064*clip(h)),(h-.342)/.31)
    blush = smooth(1.05,.65,inside+f)*smooth(-.075,.045,v)*smooth(.0,.16,h)
    edging = smooth(.61,.97,np.hypot(u/w,np.maximum(h-.2,0)/.7)+f)*smooth(.01,.18,h)
    bib = smooth(.105,-.11,z+.34-.23*smooth(.38,1.08,abs(x))-.05*smooth(-.65,.45,y)+f)
    cream = np.maximum.reduce([bib,edging,smooth(.61,.85,h)])*(1-blush)
    eyes = smooth(1.56,.60,np.hypot((abs(x)-.275)/.15,(z+.06)/.21))*smooth(-.44,-.72,y)
    return cream,blush,eyes


# 将数据创建为场景对象并挂到指定集合。
def make_obj(name,data,collection):
    obj = bpy.data.objects.new(name,data)
    collection.objects.link(obj)
    return obj


# 创建 Blender 预览材质并返回材质和主着色节点。
def material(name,color):
    m = bpy.data.materials.new(name)
    if not m.use_nodes: m.use_nodes = True
    m.diffuse_color = (*color,1)
    bs = m.node_tree.nodes.get("Principled BSDF")
    bs.inputs["Base Color"].default_value = (*color,1)
    bs.inputs["Roughness"].default_value = .72
    return m,bs


# 仅选中目标对象，让后续 Blender 操作作用于它。
def focus(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


verts,faces = sculpt()
mesh = bpy.data.meshes.new("Fox | quad cage")
mesh.from_pydata(verts.tolist(),[],faces.tolist())
mesh.update()
head = make_obj("SM_FoxHead",mesh,body)
focus(head)
bpy.ops.object.shade_smooth()
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.mesh.normals_make_consistent(inside=False)
bpy.ops.uv.smart_project(angle_limit=1.22,island_margin=.006)
bpy.ops.object.mode_set(mode="OBJECT")
mesh.uv_layers.active.name = "FurUV"
cream,pink,eyes = masks(verts)
mat,bs = material("Fox | violet undercoat",(.12,.033,.46))
mesh.materials.append(mat)
col = mesh.color_attributes.new(name="Coat",type="FLOAT_COLOR",domain="POINT")
rgb = np.outer(1-cream-pink,[.074,.011,.31])+np.outer(cream,[.71,.65,.85])+np.outer(pink,[.55,.061,.21])
col.data.foreach_set("color", np.c_[rgb,np.ones(len(verts))].astype("f").ravel())
node = mat.node_tree.nodes.new("ShaderNodeVertexColor")
node.layer_name = "Coat"
mat.node_tree.links.new(node.outputs[0],bs.inputs["Base Color"])
for title,data in [("Cream",cream),("InnerEar",pink),("EyeClearance",eyes)]:
    att = mesh.attributes.new(title,"FLOAT","POINT")
    att.data.foreach_set("value",data.astype("f"))
sub = head.modifiers.new("Silhouette","SUBSURF")
sub.levels = 1
sub.render_levels = 1
# Rounded luminous capsules, separate for changing expression.
lightmat,bs = material("Eyes | moonlight",(1,.975,1))
bs.inputs["Emission Color"].default_value = (.94,.97,1,1)
bs.inputs["Emission Strength"].default_value = 5
for side,tag in [(-1,"L"),(1,"R")]:
    x,z = side*.275,-.06
    y = -.85
    for _ in range(10):
        y += field(x,y,z)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=32,ring_count=24,location=(x+side*.026,y-.136,z))
    eye = bpy.context.object
    eye.name = "SM_FoxEye_"+tag
    for c in list(eye.users_collection):
        c.objects.unlink(eye)
    body.objects.link(eye)
    for v in eye.data.vertices:
        v.co.x *= .046
        v.co.y *= .034
        v.co.z = .058*v.co.z+(.059 if v.co.z>0 else -.059)
    eye.rotation_euler.z = side*.20
    eye.data.materials.append(lightmat)
    bpy.ops.object.shade_smooth()

# Export only the base and the eyes. Blender hair stays independent of the UE groom.
focus(head)
for obj in body.objects:
    obj.select_set(True)
bpy.ops.export_scene.fbx(filepath=str(out/"SM_FoxHead.fbx"),use_selection=True,object_types={"MESH"},
    axis_forward="-Y",axis_up="Z",bake_anim=False,mesh_smooth_type="FACE",use_mesh_modifiers=False)

# 按三角形面积分配毛根，再在面内均匀取点，避免细分密集处长出更多毛。
mesh.calc_loop_triangles()
tris = np.asarray([t.vertices[:] for t in mesh.loop_triangles])
loops = np.asarray([t.loops[:] for t in mesh.loop_triangles])
uvs = np.asarray([p.uv[:] for p in mesh.uv_layers.active.data])
normal = np.asarray([v.normal[:] for v in mesh.vertices])
a,b,c = verts[tris].transpose(1,0,2)
area = np.linalg.norm(np.cross(b-a,c-a),axis=1)
N = 175000
pick = rng.choice(len(area),N,p=area/area.sum())
bary = rng.dirichlet(np.ones(3),N)
# 用同一组重心坐标插值位置、法线和 UV，让三者对应同一个毛根。
def interp(values):
    return np.einsum("ij,ijk->ik",bary,values)
p = interp(verts[tris[pick]])
n = unit(interp(normal[tris[pick]]))
uv = interp(uvs[loops[pick]])
x,y,z = p.T
white,rose,clear = masks(p)
_,u,h,v,w = ear(x,y,z)
ear_weight = smooth(-.055,.20,h)[:,None]
sweep = np.stack([1.18*x,.65*(y+.94),z-.19-.30*white],1)
sweep = sweep*(1-ear_weight)+ear_weight*np.stack([np.sign(x)*(.60+.4*u),.05*x,.83-.45*u],1)
comb = sweep/np.maximum(.65,np.linalg.norm(sweep,axis=1,keepdims=True))
# 去掉沿法线的分量，让梳理方向贴着头部表面。
comb -= n*np.sum(comb*n,axis=1)[:,None]
# Smooth coherent curl plus a small number of long, less constrained guard hairs.
noise = np.stack([np.cos(20*z+8*y),np.sin(18*x+13*z),np.sin(22*y+6*x)],1)
guards = (rng.random(N)<.085).astype(float)
jitter = rng.normal(size=p.shape)*(.065+.10*guards[:,None])
# Brush the brow to one side, softening the radial part above the eyes.
comb[:,0] += .26*np.exp(-((x/.42)**2+(z/.35)**2))*smooth(-.32,-.68,y)
tuft = np.sin(46*p+1.35*noise)
tuft -= n*np.sum(n*tuft,axis=1)[:,None]
tangent = unit(n+comb*.84+noise*.19+tuft*.095+jitter)
lengths = .219*(1+.16*white-.58*rose-.66*clear)*(.80+.33*rng.random(N)+.24*guards)
lengths *= 1-.22*smooth(.48,.9,h)
# 每根毛采五个点，对应条带的四段。根部步长为零，越往毛尖卷曲和下垂越明显。
steps = np.linspace(0,1,5)[None,:,None]
wave = unit(.8*noise+comb)*.095
guides = p[:,None,:]+lengths[:,None,None]*steps*(
    tangent[:,None,:] + (steps-.45)*wave[:,None,:] + steps*np.array([0,0,-.065]))
radius = (.00235+.00085*rng.random(N))[:,None]*(1-.94*steps[0,:,0]**1.45)
tones = np.where(rose>rng.random(N),2,np.where(white>rng.random(N),1,0))
for idx,(name,base,mid,tip) in enumerate([
    ("Violet",(.048,.007,.29),(.32,.075,.88),(.71,.44,1.0)),
    ("Vanilla",(.55,.48,.72),(.936,.88,1),(.995,.984,1)),
    ("Rose",(.41,.059,.20),(.98,.28,.49),(1,.57,.78))]):
    mask = tones==idx
    count = int(mask.sum())
    hair = bpy.data.hair_curves.new(name)
    hair.add_curves([5]*count)
    hair.attributes["position"].data.foreach_set("vector",guides[mask].astype("f").ravel())
    rad = hair.attributes.new("radius","FLOAT","POINT")
    rad.data.foreach_set("value",radius[mask].astype("f").ravel())
    hair.surface = head
    hair.surface_uv_map = "FurUV"
    coord = hair.attributes.new("surface_uv_coordinate","FLOAT2","CURVE")
    coord.data.foreach_set("vector",uv[mask].astype("f").ravel())
    obj = make_obj("Groom | "+name,hair,fur)
    obj.parent = head
    m,b = material("Velvet | "+name,mid)
    b.inputs["Roughness"].default_value=.52
    b.inputs["Specular IOR Level"].default_value=.24
    tree = m.node_tree
    ramp = tree.nodes.new("ShaderNodeValToRGB")
    ramp.location=(-400,200)
    stops = ramp.color_ramp.elements
    stops[0].color=(*base,1)
    stops[1].color=(*tip,1)
    stops.new(.63).color=(*mid,1)
    info = tree.nodes.new("ShaderNodeHairInfo")
    info.location=(-670,180)
    tree.links.new(info.outputs["Intercept"],ramp.inputs["Fac"])
    tree.links.new(ramp.outputs["Color"],b.inputs["Base Color"])
    hair.materials.append(m)

# 让对象的局部负 Z 轴朝向目标。
def aim(obj,target):
    obj.rotation_euler=(Vector(target)-obj.location).to_track_quat("-Z","Y").to_euler()


# 创建对准头部的正交预览相机。
def camera(name,pos):
    cam = make_obj(name,bpy.data.cameras.new(name),studio)
    cam.location=pos
    cam.data.type="ORTHO"
    cam.data.ortho_scale=3.65
    aim(cam,(0,0,.16))
    return cam


front = camera("Front",(0,-6,.25))
profile = camera("Three quarter",(3.8,-5,1.15))
for name,pos,color,power,size in [
    ("Softbox",(-3,-4,5),(1,.87,.96),330,4),
    ("Face",(0,-4,.25),(1,.8,.91),145,3),
    ("Fill",(3,-3,1),(.65,.72,1),145,3),
    ("Rim",(1.5,2,3),(.61,.74,1),440,2.5),
    ("Peach",(-3,.6,.4),(1,.46,.56),100,2)]:
    lamp = make_obj(name,bpy.data.lights.new(name,"AREA"),studio)
    lamp.location=pos
    lamp.data.energy=power
    lamp.data.color=color
    lamp.data.shape="DISK"
    lamp.data.size=size
    aim(lamp,(0,0,.2))
scene.world = bpy.data.worlds.new("Twilight")
scene.world.use_nodes = True
scene.world.node_tree.nodes.get("Background").inputs["Color"].default_value = (.016,.012,.048,1)
scene.render.engine="CYCLES"
scene.cycles.samples=14
scene.cycles.max_bounces=3
scene.cycles.use_denoising=True
scene.render.resolution_x=1200
scene.render.resolution_y=960
scene.render.resolution_percentage=100
scene.render.image_settings.file_format="PNG"
scene.camera=front
focus(head)
for screen in bpy.data.screens:
    for ar in screen.areas:
        if ar.type=="VIEW_3D":
            sp=ar.spaces.active
            sp.overlay.show_overlays=False
            sp.shading.color_type="MATERIAL"
            sp.region_3d.view_rotation=front.rotation_euler.to_quaternion()
            sp.region_3d.view_distance=4.8
            sp.region_3d.view_location=(0,0,.16)
            sp.region_3d.view_perspective="ORTHO"
studio.hide_select=True
scene.render.filepath="//FoxFront.png"
bpy.ops.wm.save_as_mainfile(filepath=str(out/"Fox.blend"),compress=True)
prefs=bpy.context.preferences.addons["cycles"].preferences
if any(d.type=="OPTIX" for d in prefs.get_devices_for_type("OPTIX")):
    prefs.compute_device_type="OPTIX"
    for d in prefs.devices:
        d.use=d.type=="OPTIX"
    scene.cycles.device="GPU"
for cam,name in [(front,"FoxFront"),(profile,"FoxAngle")]:
    scene.camera=cam
    scene.render.filepath=str(root/"Saved"/(name+".png"))
    bpy.ops.render.render(write_still=True)
