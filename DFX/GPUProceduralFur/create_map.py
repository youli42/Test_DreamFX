"""Author the dedicated map once in an isolated Unreal Editor session."""
import unreal as ue

root = "/Game/GPUProceduralFur"
path = root + "/Maps/L_GPUProceduralFurDemo"
if "-CreateFoxMap" not in ue.SystemLibrary.get_command_line():
    raise RuntimeError("Use a dedicated editor process with -CreateFoxMap")
actors = ue.get_editor_subsystem(ue.EditorActorSubsystem)
assets = ue.get_editor_subsystem(ue.EditorAssetSubsystem)
assert not assets.does_asset_exist(path), "Map exists. Edit it in UE to preserve authored changes."


def load(name):
    asset = ue.load_asset(name)
    assert asset, name
    return asset


world = ue.EditorLoadingAndSavingUtils.new_blank_map(False)
settings = ue.GameplayStatics.get_actor_of_class(world, ue.WorldSettings)
settings.set_editor_property("default_game_mode", ue.FoxDemoGameMode.static_class())


def spawn(cls, name, folder, xyz=(0,0,0), yaw=0, tag=None):
    item = actors.spawn_actor_from_class(cls,ue.Vector(*xyz),ue.Rotator(yaw=yaw))
    item.set_actor_label(name)
    item.set_folder_path(folder)
    if tag:
        item.tags = [ue.Name(tag)]
    return item


def environment(name, mesh, material, pos, scale):
    item = spawn(ue.StaticMeshActor,name,"Environment",pos)
    sm = item.static_mesh_component
    sm.set_static_mesh(load("/Engine/BasicShapes/"+mesh))
    sm.set_material(0,load(root+"/Material/"+material))
    sm.set_collision_profile_name("NoCollision")
    sm.set_cast_shadow(False)
    item.set_actor_scale3d(ue.Vector(*scale))


subject = spawn(ue.NiagaraActor,"Violet Fox","Fox",tag="FoxSubject")
fx = subject.get_component_by_class(ue.NiagaraComponent)
fx.set_asset(load(root+"/Niagara/NS_GPUProceduralFur"))
proxy = spawn(ue.StaticMeshActor,"Brush Surface","Fox",tag="FoxTrace")
proxy.set_actor_hidden_in_game(True)
sm = proxy.static_mesh_component
sm.set_mobility(ue.ComponentMobility.MOVABLE)
sm.set_static_mesh(load(root+"/Mesh/SM_FoxHead"))
sm.set_visibility(False)
sm.set_cast_shadow(False)
sm.set_collision_profile_name("BlockAll")
environment("Moonlit Mountains and Lanterns","Sphere","M_FoxNight",(0,0,0),(60,60,60))
environment("Moon Pool","Cylinder","M_FoxMoonPool",(0,0,-57),(1.36,1.36,.04))

post = spawn(ue.PostProcessVolume,"Fixed Exposure","Environment",(0,0,-120))
post.set_editor_property("unbound", True)
pp = post.get_editor_property("settings")
for key,value in [
    ("auto_exposure_method",ue.AutoExposureMethod.AEM_MANUAL),
    ("auto_exposure_apply_physical_camera_exposure",False),
    ("auto_exposure_bias",0.0),("motion_blur_amount",0.0),("bloom_intensity",.35),
    ("vignette_intensity",.28)
]:
    pp.set_editor_property("override_"+key,True)
    pp.set_editor_property(key,value)
post.set_editor_property("settings",pp)

cam = spawn(ue.CameraActor,"Fox Orbit Camera","Camera",(0,243,9),-90,"FoxCamera")
cam.camera_component.set_field_of_view(68)
spawn(ue.PlayerStart,"Player Start","Camera",(0,340,12),-90)
actors.set_selected_level_actors([])
ue.get_editor_subsystem(ue.UnrealEditorSubsystem).set_level_viewport_camera_info(
    ue.Vector(0,195,6),ue.Rotator(yaw=-90))
assert ue.EditorLoadingAndSavingUtils.save_map(world,path)
ue.log("FOX_MAP_SAVED "+path)
