# Test_DreamFX

UE 5.8 特效实验工程，使用 DreamFX 编写 Niagara 粒子系统，使用 DreamShader 编写材质和渲染 Pass。

## 效果与演示入口

在内容浏览器中搜索地图名即可打开对应演示。

### SpiderWeb 程序化蛛网

打开 [L_SpiderWebDemo](Content/SpiderWeb/Maps/L_SpiderWebDemo.umap)，可直接查看平地、斜坡、楼梯、立墙、半球和直角转角上的蛛网。
点击播放后按 1–6 切换测试台，按 C 清空，按住左键拖动可连续铺网，按 V 切换单网和融合模式。
首次构建及完整操作见 [蛛网示例说明](DreamSource/Shader/SpiderWeb/README.md)。

### Boids 群体模拟

单群或多群粒子通过分离、对齐和聚合形成集群运动。

演示地图为 `LE_Boids`、`LE_Boids_MultiSchool`。

![五群彩色粒子绕过柱形障碍物](RawContent/ReadmeContent/Boids.webp)

### NeighborGrid3D 邻域网格

彩球相互碰撞、分离，调试网格显示粒子分布。

演示地图为 `LE_NeighborGrid3D_Show`、`LE_NeighborGrid3D`。

![彩球从密集球团中分离并散开](RawContent/ReadmeContent/NeighborGrid3D.webp)

### Scan 场景扫描

扫描波向外扩散，显现场景网格和物体轮廓。

演示地图为 `L_BaseShowScan`。

![场景扫描展开，网格和轮廓显现后消退](RawContent/ReadmeContent/Scan.webp)

### Niagara Distort 角色扰动

角色轮廓内出现分块错位和横向撕裂。

演示地图为 `L_NiagaraDistortDemo`。

![机器人轮廓内的画面错位](RawContent/ReadmeContent/Distort.webp)

### ScreenSpaceFluid 屏幕空间流体实验

染料随流场扩散，叠加雾气和轮廓折射。

演示地图为 `L_FluidDepthTest`。

![红色流体扭曲方块轮廓](RawContent/ReadmeContent/Fluid.webp)

### TOD 昼夜天气

昼夜循环与晴、阴、雾、雨、雪、雷暴等天气变化。

演示地图为 `L_TOD_Test`。

![石阵的清晨与黄昏](RawContent/ReadmeContent/TOD.webp)

### Grid Dive 虚拟世界转场

碎片迎面掠过，镜头穿过网格隧道后揭开目标场景。

在 PIE 控制台执行 `Transit.GridDive`。

![穿过发光网格隧道的转场](RawContent/ReadmeContent/GridDive.webp)

### Niagara 基础示例

瞬间爆裂、魔法喷泉、卷曲烟雾。

演示地图为 `L_NiagaraShowcase`。

![HelloBurst 爆裂粒子近景](RawContent/ReadmeContent/Samples.webp)

## 源码目录

特效、材质和界面源码分别位于 [DreamSource/FX](DreamSource/FX)、[DreamSource/Shader](DreamSource/Shader) 和 [DreamSource/UI](DreamSource/UI)。

## 首次构建

全新克隆需安装 Git LFS，在工程根目录执行 `git submodule update --init --recursive` 和 `git lfs pull`。
关闭编辑器，使用 UE 5.8 编译 `Test_DreamFXEditor`（Win64，Development Editor）。然后在工程根目录执行以下命令。

```powershell
pwsh -File Plugins/DreamFX/.skill/dfx.ps1 build -All -Force
pwsh -File Plugins/DreamFX/.skill/dfx.ps1 verify -All
```

如需指定引擎安装目录，在命令末尾添加 `-Engine 'C:\Program Files\Epic Games\UE_5.8'`。
全量强制构建先补齐 Niagara 所需的绒狐网格、纹理和各示例的材质，再生成 Niagara 资产。
已有的前置资产会保留。要更新绒狐原始数据或生成演示关卡的夜景和 UI，见[绒狐完整构建说明](DreamSource/FX/GPUProceduralFur/README.md)。
