"""Author the persistent SpiderWeb level in a dedicated UE editor, once."""
import math
import unreal as ue

ROOT = "/Game/SpiderWeb"
MAP = ROOT + "/Maps/L_SpiderWebDemo"
if "-CreateWebMap" not in ue.SystemLibrary.get_command_line():
    raise RuntimeError("Use a separate UnrealEditor process with -CreateWebMap")
actors = ue.get_editor_subsystem(ue.EditorActorSubsystem)
assets = ue.get_editor_subsystem(ue.EditorAssetSubsystem)
if assets.does_asset_exist(MAP):
    raise RuntimeError("Map already exists. Edit it in the level editor to preserve user changes.")


def load(path):
    result = ue.load_asset(path)
    if not result:
        raise RuntimeError("Missing " + path)
    return result


stage = load(ROOT + "/Material/M_WebStage")
web = load(ROOT + "/Material/MI_WebGallery")
text_material = load("/Engine/EngineMaterials/UnlitText")
cube = load("/Engine/BasicShapes/Cube")
sphere = load("/Engine/BasicShapes/Sphere")
world = ue.EditorLoadingAndSavingUtils.new_blank_map(False)
settings = ue.GameplayStatics.get_actor_of_class(world, ue.WorldSettings)
settings.set_editor_property("default_game_mode", ue.WebDemoGameMode.static_class())

names = ["Flat", "Ramp", "Stairs", "Wall", "Dome", "Corner"]


def spawn(cls, label, pos, station=0, pitch=0, yaw=0):
    rotation = ue.Rotator(pitch=pitch, yaw=yaw)
    obj = actors.spawn_actor_from_class(cls, ue.Vector(*pos), rotation)
    obj.set_actor_label(label)
    obj.set_actor_rotation(rotation, False)
    obj.set_folder_path(f"{station:02d} {names[station-1]}" if station else "Stage")
    if station:
        obj.tags = [ue.Name(f"WebTarget{station}")]
    return obj


def block(label, pos, dimensions, station=0, pitch=0, mesh=cube):
    actor = spawn(ue.StaticMeshActor, label, pos, station, pitch)
    comp = actor.static_mesh_component
    comp.set_static_mesh(mesh)
    comp.set_material(0, stage)
    comp.set_collision_profile_name("BlockAll" if station else "NoCollision")
    comp.set_editor_property("receives_decals", bool(station))
    comp.set_cast_shadow(False)
    actor.set_actor_scale3d(ue.Vector(*(v/100 for v in dimensions)))
    return actor


def projector(station, center, pitch, depth, length=450):
    actor = spawn(ue.DecalActor, names[station-1] + " | Web", center, station, pitch)
    comp = actor.get_component_by_class(ue.DecalComponent)
    comp.set_editor_property("decal_size", ue.Vector(depth, 360, length))
    comp.set_fade_screen_size(0)
    comp.set_decal_material(web)
    actor.set_actor_rotation(ue.Rotator(pitch=pitch), False)


def caption(index, pos, angle):
    label = f"{index:02d}    {names[index-1].upper()}"
    obj = spawn(ue.TextRenderActor, label, pos, pitch=angle, yaw=180)
    text = obj.get_component_by_class(ue.TextRenderComponent)
    text.set_text(label)
    text.set_text_material(text_material)
    text.set_horizontal_alignment(ue.HorizTextAligment.EHTA_CENTER)
    text.set_vertical_alignment(ue.VerticalTextAligment.EVRTA_TEXT_CENTER)
    text.set_text_render_color(ue.Color(164, 212, 246, 255))
    text.set_world_size(46)
    text.set_collision_profile_name("NoCollision")
    text.set_editor_property("receives_decals", False)


block("Grid floor", (0, 0, -100), (20000, 20000, 40))
block("Flat platform", (0, -800, 72), (900, 720, 220), 1)
projector(1, (0, -800, 182), -90, 44)

angle = math.atan2(26, 60)
span = 450 / math.cos(angle)
block("23 degree ramp", (20*math.sin(angle), 0, 182-20*math.cos(angle)),
      (2*span, 720, 40), 2, math.degrees(angle))
projector(2, (0, 0, 182), math.degrees(angle)-90, 44, span)

for i in range(15):
    height = (i+1)*26
    block(f"Step {i+1:02d}", ((i-7)*60, 800, height/2-26), (60, 720, height), 3)
tilt = math.pi/4-angle
projector(3, (0, 800, 182), -45, (span*math.sin(tilt)+26)/0.75, span*math.cos(tilt))

for i, y in enumerate((-800, 0, 800)):
    block(names[i+3] + " plinth", (980, y, 200), (880, 720, 560))
    caption(i+1, (-542, y, -24), 47)
    caption(i+4, (532, y, 423), 15)

block("Vertical test panel", (1085, -800, 800), (30, 720, 640), 4)
projector(4, (1070, -800, 800), 0, 36, 320)
block("Curved test shell", (980, 0, 480), (696, 696, 580), 5, mesh=sphere)
projector(5, (980, 0, 625), -90, 204, 350)

block("Corner | tread", (845, 800, 493), (450, 720, 26), 6)
block("Corner | return", (1083, 800, 718), (26, 720, 424), 6)
projector(6, (1070, 800, 506), -45, 448, 450/math.sqrt(2))

post = spawn(ue.PostProcessVolume, "Exposure", (0, 0, -160))
post.set_editor_property("unbound", True)
pp = post.get_editor_property("settings")
for key, value in (("auto_exposure_method", ue.AutoExposureMethod.AEM_MANUAL),
                   ("auto_exposure_apply_physical_camera_exposure", False),
                   ("auto_exposure_bias", 0.0), ("motion_blur_amount", 0.0),
                   ("bloom_intensity", 0.45), ("vignette_intensity", 0.24)):
    pp.set_editor_property("override_"+key, True)
    pp.set_editor_property(key, value)
post.set_editor_property("settings", pp)

spawn(ue.PlayerStart, "Start", (-820, 0, 180))
actors.set_selected_level_actors([])
ue.get_editor_subsystem(ue.UnrealEditorSubsystem).set_level_viewport_camera_info(
    ue.Vector(-1550, 0, 1860), ue.Rotator(pitch=-38))
if not ue.EditorLoadingAndSavingUtils.save_map(world, MAP):
    raise RuntimeError("Could not save " + MAP)
ue.log("WEB_MAP_SAVED " + MAP)
