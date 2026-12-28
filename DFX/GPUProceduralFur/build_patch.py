"""Build the shared 32-strand mesh in an Unreal Python commandlet."""
from pathlib import Path
import unreal

folder = "/Game/GPUProceduralFur/Mesh"
name = "SM_FurPatch"
path = Path(unreal.Paths.convert_relative_path_to_full(unreal.Paths.project_saved_dir())) / (name + ".obj")
with path.open("w", encoding="ascii") as obj:
    obj.write("o SM_FurPatch\n")
    for strand in range(32):
        for row in range(5):
            for side in range(2):
                obj.write(f"v {2*strand+side} {row} 0\n")
                # Leave gaps so interpolating across a strand never changes its ID.
                obj.write(f"vt {2*strand+side} {1-row/4}\n")
            if row:
                a = 10*strand + 2*row - 1
                for tri in ((a,a+1,a+2),(a+2,a+1,a+3)):
                    obj.write("f " + " ".join(f"{i}/{i}" for i in tri) + "\n")

task = unreal.AssetImportTask()
task.filename = str(path)
task.destination_path = folder
task.automated = True
task.replace_existing = True
task.save = True
unreal.AssetToolsHelpers.get_asset_tools().import_asset_tasks([task])
mesh = unreal.load_asset(f"{folder}/{name}")
assert mesh and mesh.get_num_triangles(0) == 256, task.imported_object_paths
unreal.log("FUR_PATCH_OK")
