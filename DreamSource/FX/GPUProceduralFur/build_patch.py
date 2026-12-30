# 生成共享网格 SM_FurPatch。每簇 32 根条带，每根四段，真实形状由 ExpandPatch 在绘制时重建。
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
                # 第 i 根的两边取 U=2i 和 2i+1，材质用 floor(U/2) 就能在整条带上读到相同编号。
                obj.write(f"vt {2*strand+side} {1-row/4}\n")
            if row:
                # 每根有五排左右顶点。将相邻两排连成两个三角形，OBJ 索引从 1 开始。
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
