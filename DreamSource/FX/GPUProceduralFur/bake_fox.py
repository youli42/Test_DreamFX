# 把 Blender 毛发烘焙成 T_FoxStrands。先按根位分簇，再分别写入簇信息和逐根曲线。
"""Bake the editable Fox.blend curves for Niagara. Run with Blender in background."""
from pathlib import Path
import struct
import bpy
import numpy as np

folder = Path(__file__).resolve().parents[3] / "RawContent/GPUProceduralFur"
bpy.ops.wm.open_mainfile(filepath=str(folder / "Fox.blend"))
samples, coats = [], []
for name, code in (("Violet", 32), ("Vanilla", 128), ("Rose", 224)):
    ob = bpy.data.objects["Groom | " + name]
    hair = ob.data
    assert len(hair.points) == len(hair.curves)*5
    coords = np.empty(len(hair.points)*3, dtype=np.float32)
    hair.attributes["position"].data.foreach_get("vector", coords)
    world = np.asarray(ob.matrix_world)
    # 与头模导入保持一致，米转厘米后缩放一半，并把 Blender 的 −Y 映射到 UE 的 +Y。
    points = (coords.reshape(-1, 5, 3) @ world[:3,:3].T + world[:3,3])*[50,-50,50]
    samples.append(points)
    coats.append(np.full(len(points), code, dtype=np.uint8))

strands = np.concatenate(samples)
coat = np.concatenate(coats)
assert len(strands) == 175000
# 沿毛根分布最宽的轴递归切分，每簇最多 32 根，尽量让相邻毛发共享运动。
def split(ids):
    if len(ids) <= 32:
        yield ids
        return
    roots = strands[ids, 0]
    axis = np.ptp(roots, axis=0).argmax()
    mid = ((len(ids)+31)//64)*32
    indices = ids[np.argpartition(roots[:,axis], mid)]
    yield from split(indices[:mid])
    yield from split(indices[mid:])

groups = list(split(np.arange(len(strands))))
# 只打乱簇的顺序，低密度档截取前一部分时仍能覆盖整张脸。
np.random.default_rng(1207).shuffle(groups)
atlas = np.zeros((2048,1024,4),dtype=np.uint8)


# 将厘米坐标平移到正区间，以 0.0025 厘米为单位量化，再拆成高低字节。
def encode(points):
    # FurSeed 和 ExpandPatch 用相同的偏移量和精度解码。
    q = np.rint((points+80)*400)
    assert q.max() < 65536 and q.min() >= 0
    return (q//256).astype(np.uint8), (q%256).astype(np.uint8)


for i, ids in enumerate(groups):
    rows = strands[ids]
    # 前 18 行分三组，每组 6 行，依次存簇中心高字节、低字节和静止毛流。
    y, x = divmod(i,1024)
    atlas[y,x,:3], atlas[y+6,x,:3] = encode(rows[:,0].mean(axis=0))
    tangent = (rows[:,1]-rows[:,0]).mean(axis=0)
    atlas[y+12,x,:3] = np.rint(127.5*(1+tangent/np.linalg.norm(tangent)))
    y, x = divmod(i*32,1024)
    # 第 32 行起每根毛占一列的 10 个像素，五个采样点各用两行，A 通道分别存色区和毛长。
    section = atlas[32+10*y:42+10*y,x:x+len(ids)]
    section[::2,:,:3],section[1::2,:,:3] = encode(rows.transpose(1,0,2))
    section[::2,:,3] = coat[ids]
    length = np.linalg.norm(np.diff(rows,axis=1),axis=2).sum(axis=1)
    section[1::2,:,3] = np.clip(np.rint(length*12),1,255)

# 把位置和朝向接近的小簇聚成大束，为材质烘焙收拢方向与强度。
def bake_locks(atlas, count):
    # 把毛流放大到 10 厘米尺度参与距离计算，避免耳朵两侧只因根位相近就合成一束。
    y, x = divmod(np.arange(count), 1024)
    roots = (atlas[y,x,:3]*256.0 + atlas[y+6,x,:3])/400.0 - 80.0
    axes = atlas[y+12,x,:3]/127.5 - 1.0
    axes /= np.linalg.norm(axes, axis=1, keepdims=True)
    features = np.column_stack((roots, axes*10.0))
    # 从已打乱的簇中取 240 个初始中心，交替分配最近中心并求均值。
    centers = features[:240].copy()
    for _ in range(6):
        ids = np.concatenate([
            np.square(chunk[:,None,:] - centers).sum(axis=2).argmin(axis=1)
            for chunk in np.array_split(features, 32)
        ])
        sums = np.zeros_like(centers)
        np.add.at(sums, ids, features)
        sizes = np.bincount(ids, minlength=len(centers))[:,None]
        np.divide(sums, sizes, out=centers, where=sizes>0)

    # 比较沿毛流伸出 10 厘米后的位置，只保留横向偏移。第 18～23 行的 A 通道存整束共用的强度。
    diff = centers[ids] - features
    shift = diff[:,:3] + diff[:,3:]
    shift -= axes * (shift*axes).sum(axis=1, keepdims=True)
    atlas[y+18,x,:3] = np.clip(np.rint(shift*8.0)+128, 0, 255)
    atlas[y+18,x,3] = np.random.default_rng(1301).integers(182,256,len(centers))[ids]


bake_locks(atlas, len(groups))
with (folder / "T_FoxStrands.tga").open("wb") as f:
    f.write(struct.pack("<BBB9xHHBB",0,0,2,1024,2048,32,40))
    f.write(atlas[:,:,[2,1,0,3]].tobytes())
print("Fox atlas",len(groups),len(strands))
