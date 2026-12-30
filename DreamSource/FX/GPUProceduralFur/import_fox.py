# 导入头模与毛发图集，校验材质槽和尺寸，并让纹理保留烘焙时的字节值。
"""Keep the head and both eyes in one static mesh with two material slots."""
from pathlib import Path
import sys
import unreal as ue

raw = Path(__file__).resolve().parents[3] / "RawContent/GPUProceduralFur"
folder = "/Game/GPUProceduralFur/Mesh"
tools = ue.AssetToolsHelpers.get_asset_tools()
missing_only = "--missing-only" in sys.argv


# 检查源文件已从 LFS 取回并导入 UE，在仅补缺模式下跳过已有资产。
def import_asset(filename, options=None):
    if missing_only and ue.EditorAssetLibrary.does_asset_exist(f"{folder}/{Path(filename).stem}"):
        return None
    with (raw / filename).open("rb") as source:
        if source.read(64).startswith(b"version https://git-lfs.github.com/spec/"):
            raise RuntimeError(f"{filename} is a Git LFS pointer. Run git lfs pull before building.")
    task = ue.AssetImportTask()
    task.filename = str(raw / filename)
    task.destination_path = folder
    task.automated = True
    task.replace_existing = True
    task.replace_existing_settings = True
    task.save = True
    if options:
        task.options = options
    tools.import_asset_tasks([task])
    ue.log("FOX_IMPORT " + str(task.imported_object_paths))
    objects = task.get_objects()
    if not objects:
        raise RuntimeError(f"Failed to import {filename}")
    return objects[0]


ui = ue.FbxImportUI()
ui.set_editor_property("automated_import_should_detect_type", False)
ui.mesh_type_to_import = ue.FBXImportType.FBXIT_STATIC_MESH
ui.import_mesh = True
ui.import_materials = False
ui.import_textures = False
ui.import_as_skeletal = False
data = ui.static_mesh_import_data
data.set_editor_property("combine_meshes", True)
# 这里的缩放要与 bake_fox.py 的坐标换算一致，否则毛根会偏离头模。
data.set_editor_property("import_uniform_scale", 0.5)
data.set_editor_property("auto_generate_collision", False)
data.set_editor_property("generate_lightmap_u_vs", False)
data.set_editor_property("vertex_color_import_option", ue.VertexColorImportOption.REPLACE)
mesh = import_asset("SM_FoxHead.fbx", ui)

if mesh:
    slots = [str(s.material_slot_name) for s in mesh.static_materials]
    assert len(slots) == 2 and slots[0].startswith("Eyes") and slots[1].startswith("Fox"), slots
    assert abs(mesh.get_bounds().box_extent.x - 57.53) < 0.1
    mesh.set_editor_property("allow_cpu_access", True)
    ue.EditorAssetLibrary.save_loaded_asset(mesh)
atlas = import_asset("T_FoxStrands.tga")
if atlas:
    # 图集存的是坐标字节。关闭颜色转换和多级纹理，防止相邻行的高低字节混合。
    atlas.set_editor_property("compression_settings", ue.TextureCompressionSettings.TC_VECTOR_DISPLACEMENTMAP)
    atlas.set_editor_property("srgb", False)
    atlas.set_editor_property("never_stream", True)
    atlas.set_editor_property("mip_gen_settings", ue.TextureMipGenSettings.TMGS_NO_MIPMAPS)
    atlas.set_editor_property("filter", ue.TextureFilter.TF_NEAREST)
    ue.EditorAssetLibrary.save_loaded_asset(atlas)
ue.log("FOX_IMPORT_OK")
