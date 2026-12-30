# DreamSource/FX/Boids — 基于 NeighborGrid3D 的 Boids 集群（文本源）

工作区横跨两棵树（Niagara 文本源在 DreamSource/FX，关卡在 UE Content）：

| 位置 | 内容 | 对应引擎路径 |
| --- | --- | --- |
| `DreamSource/FX/Boids/Niagara/` | `NS_Boids.dfs`（Niagara 系统）文本源 | 构建到 `/Game/Boids/Niagara/NS_Boids`（原位） |
| `DreamSource/FX/Boids/Niagara/NM/` | 7 份 `.dfm`（模块）文本源（含调试网格 `BoidsDebugGrid`） | 构建到 `/Game/Boids/Niagara/NM/...`（原位） |
| `DreamSource/FX/Boids/Niagara/NE/` | `BoidsDebugGrid.dfe`（可复用调试发射器）。`.dfe` 自身不产资产（DFX5097），由 `.dfs` 的 `from` 拷入 | 无（只有文本源） |
| `Content/Boids/Niagara/NM/` | 上述 `.dfm` 的构建产物（`.uasset`，不入库） | 同上 |
| `Content/Boids/Maps/` | 关卡。`.umap` 无法由 DFX 文本表达，在编辑器内创建后保存到这里（`.gitignore` 只收 `.uasset`/`.umap`，无需占位文件） | `/Game/Boids/Maps/...` |

## 三个学习阶段

在内容浏览器打开 `/Game/Boids/Niagara/`，双击下表中的系统即可分别预览。要在场景里比较，打开 `/Game/Boids/Maps/LE_Boids` 看第一阶段，打开 `/Game/Boids/Maps/LE_Boids_MultiSchool` 看第三阶段的五群鱼交会与归队。

| 系统 | 发射器和行为 | 观察重点 |
| --- | --- | --- |
| `NS_Boids` | 原 `Boids` 发射器。局部对齐、聚合、分离与水平巡游偏好 | 鱼只跟随感知范围内的邻居，失联的小团可能各自游走 |
| `NS_Boids_SingleSchool` | 在第一阶段上增加共同巡游目标，`SchoolGuidance` 默认 0.85 | 大队伍按前后顺序过弯，掉队的鱼追向同一条路线 |
| `NS_Boids_MultiSchool` | 独立的 `MultiSchool` 发射器。默认两支大群各 360 条、三支小群各 60 条 | 颜色代表群身份。同群鱼一起转弯，交会时互相避让，遇到场景障碍会绕过去 |

第三阶段从 `Niagara/NE/BoidsMultiSchool.dfe` 开始读。出生时 `BoidsAssignSchool.dfm` 分配固定的 `Particles.SchoolId`，设置群色、出生位置和航向。`BoidsMultiSchoolQuery.dfm` 先对所有近邻做碰撞和分离，再用群编号筛选对齐与聚合的邻居，最后按本群的路线转向。调整 `SchoolCount`（1–6）后重启模拟；`Count` 是所有群的总鱼数。

从侧面观察多鱼群时，`SchoolDepthAmplitude` 控制目标升沉幅度（默认上限 470 cm），`SchoolDepthPeriod` 控制平均周期（默认 46 秒）。同群鱼共享升沉节奏和过弯速度，出生队形决定跟随时差。五群模式按 6∶6∶1∶1∶1 分配，小群出生椭球的各轴约为大群的 55%。其余群数按出生序号轮流均分。

在 `LE_Boids_MultiSchool` 的大纲中，`Boids Obstacles` 文件夹包含三处障碍。要把新的静态网格加入避障，给 Actor 添加 `BoidsObstacle` 标签，并为网格配置简单碰撞。发射器用 `RigidMeshCollisionQuery` 读取这些碰撞体，沿鱼的前进方向预查表面并沿切线绕行。调节 `ObstacleLookAhead`（默认 390 cm）和 `ObstacleClearance`（默认 95 cm）可以改变预查距离与绕行间距。

## 命名约定

源文件所在目录镜像资产目录：`Name=` 就是资产路径去掉 `/Game/` 前缀，`Root="Game"` → 原位构建。
例：`DreamSource/FX/Boids/Niagara/NM/BoidsQueryGrid.dfm` 的 `Name="Boids/Niagara/NM/BoidsQueryGrid"`
→ `/Game/Boids/Niagara/NM/BoidsQueryGrid`。

`NM/` 放模块、`NE/` 放可复用发射器、`Niagara/` 根放系统（与 NeighborGrid3D 的 `NS/` + `NM/` + `NE/` 分层同构）。
模块与系统分目录后，系统里的调用点必须写成 `/Game/Boids/Niagara/NM/<模块名>(...)`；
发射器用 `Emitter <名字> from "./NE/<发射器名>" { }` 拉入（路径相对引用文件解析，扩展名可省）。

## 计划（Boids 管线，复用 NeighborGrid3D）

- **复用**（按路径引用现成资产，不复制；2026-10-10 起这些基础设施已上移至共享目录
  `DreamSource/FX/Shared/NeighborGrid/`，与 NeighborGrid3D 演示目录解耦）：
  - `Shared/NeighborGrid/Scripts/NeighborGrid_InitializeGrid`（原 `NS_NeighborGrid3D_InitializeGrid`，四系统合一份）→ SystemSpawn 里 `SetNumCells`
  - `Shared/NeighborGrid/Scripts/NeighborGrid_FillGridModule`（原 `NS_NeighborGrid3D_FillGridModule`）→ Stage FillGrid
  - `Shared/NeighborGrid/NM/Grid3D_CreateUnitToWorldTransform`（图模块，编辑器内迁移）→ SystemUpdate
- **新写**：
  - `Niagara/NM/BoidsQueryGrid.dfm` — 27 邻格查询 + 分离/对齐/聚合三规则（steering 形式），
    循环骨架与 `NS_NeighborGrid3D_QueryGrid.dfm`（共享规范版，算法以 Out 为准）一致，仅替换循环体；
  - `Niagara/NS_Boids.dfs` — 系统骨架抄 `NS_NeighborGrid3D_Out.dfs`，
    删 CurlNoise/Vortex/PointAttraction/UpdateHit，速度交由三规则驱动；
  - 调试工具 2 份（`Niagara/NE/BoidsDebugGrid.dfe` + `Niagara/NM/BoidsDebugGrid.dfm`）——见下节，
    与系统解耦：系统侧只需一个 `from` 块，可以单独提交或搬到别的系统。
- **硬约束**：`CellSize = GridSize / Cells ≥ PerceptionRadius`（27 邻格必须完整覆盖感知球），
  Cells 按感知半径反推。
- **实现规则**：累加器在 `#if GPU_SIMULATION` 之前清零；矩阵输入拆 `W2URow0..3`（DFX4021）；
  `Type Particles.X = ...;` 声明行上方不得有注释；Stage 只写 `Velocity`（位置积分由引擎负责，
  Stage 运行在积分之后，勿双重积分）——唯一例外是 BoidsQueryGrid 的硬碰撞位置重叠分离
  （`In_CollisionRadius`，直接挪位置解算穿透，不经积分器，2026-10-24 止坍缩用）。
- **转向卫生**（issue #7）：`User.MaxTurnRate` 给速度方向加角速度上限（`MaxForce` 在默认参数下
  是死代码，别再指望它），**边界回收力不受该上限限制**——否则 #2 的回中被拖慢；无邻居时保持直飞
  （旧实现把期望速度算成 0，等于全速刹车到 `MinSpeed`，速度在 80↔300 之间脉动 → 箭头长度忽长
  忽短）；分离累加量近 0 时按"一个邻居满推力的 5%"死区 + 0.05→0.5 线性淡入（不让浮点噪声变成
  单位方向，而它的权重最大）；感知球边界用 `smoothstep(R×0.75, R, d)` 渐隐；模块内 `dt` 夹到
  1/30。三规则"各自单位化后加权"只对对齐/聚合成立；分离已改带幅度——近邻按 1/d 加权累加，
  合成处幅值 = 单位方向 × (1 + min(SepLen, 2))，拥挤时远压过聚合/对齐，防止聚坨到完全重叠
  （完全重合时分离累加量趋 0、被死区滤掉，旧的纯归一化版本对此无解——2026-10-24 观察到的坍缩根因）。
- **形状调优（2026-10-24）**：各向同性感知的稳态是**圆球**；要长条形鱼群靠**后方盲区**（Couzin 模型）——
  `User.BlindZoneDot` 点积阈值把对齐/聚合的正后方邻居**衰减**到 `User.BlindAttenuation`（默认 0.15，
  分离/碰撞照常），鱼追前面尾流 → 群拉成链。衰减不能是硬 0：硬 0 时掉队者（邻居全在正后方）三规则全哑、
  直飞失联（2026-10-24 实测大量蓝/红孤箭），微弱后视就是它们回群的路。
  配套参数：对齐↑聚合↓（2.2/0.6）、MaxNeighbors 40（20 在稠密时溢出丢邻居，调试网格红格）。
- **参数**：Wsep≈1.5 / Walgn≈1.0 / Wcoh≈1.0；Rsep≈0.3–0.5·R；
  MinSpeed < MaxSpeed ≤ SolveForces 的 SpeedLimit(500)。
- **边界形状**（`User.BoundaryMode`，issue #6）：`0 = Sphere`——半径 `BoundaryRadius` 的球，
  中心 `Engine.Owner.Position`；`1 = Box`——与邻域网格同尺寸/同中心/同朝向的轴对齐长方体，
  逐轴半边长 = `GridSize/2 × BoundaryMargin`。两种形状在 `BoidsQueryGrid.dfm` 里共用同一条逐轴压力公式
  （Sphere 三轴相等、退化成径向球壳），所以只有一个 `BoundaryForce`；哪个参数在哪个模式下不生效写在系统里
  各参数的 `Description` 上。`BoundaryMargin` 是 Box 唯一的越冲余量——`p = 1` 的面若与网格面重合就出格失联
  （`BoidsFillGrid` 只登记落在 `[0, NumCells)` 的粒子），别取 1。
  压力取 `max(p_i)` 而非 `length`（角上压力与面上相同，避免角落堆积），**方向取 |u_i| 最大的那一轴的面法线**：
  长方面上方向恒定、不产生切向分量。不要把 `-sign(u_i) × p_i` 归一化后当方向——靠近某面而另一轴压力更大时，
  那个混合方向会几乎垂直于该面（沿墙切向），正是要避免的贴壁环流；角落的斜向回收交给越冲项（逐轴相加）。

## 调试工具：网格可视化（可单独拿走）

三份文本源就是一个自包含的调试工具，系统侧只多一个 `from` 块：

| 文件 | 作用 |
| --- | --- |
| `Niagara/NE/BoidsDebugGrid.dfe` | 可复用发射器：`CellsX×CellsY×CellsZ` 个粒子。MeshRenderer 画格子（占用≈满格、空格小点；绿=正常、红=溢出），SpriteRenderer 用下面的文字材质在格心打出**该格粒子数量** |
| `Niagara/NM/BoidsDebugGrid.dfm` | 摆位 + 计数 + 配色：`ExecIndex → (i,j,k)` → 单元中心；读该格登记计数；写 `Scale` / `SpriteSize` / `Color` / `DynamicMaterialParameter` |
| `DreamSource/Shader/Boids/Material/M_BoidsCellCount.dss` | 数字材质（构建到 `/Game/Boids/Material/M_BoidsCellCount`）：字形取引擎材质函数 `DebugScalarValues`，**颜色取粒子色**，于是数字随状态变色（绿/红）；`Gain` 是自发光增益 |

宿主系统需要满足：声明 `User.CellsX/Y/Z` 与 `User.GridSize`、有 `DI<NeighborGrid3D> System.MyNeighborGrid3D`
且每帧有人往里面登记粒子、把该发射器声明在填充网格的发射器**之后**（前两条由 `DFX3043` 在 `from` 行上检查）。
系统里的写法（`Settings` 按 key 合并、栈与渲染器是整块替换，可在块里覆盖）：

```cpp
Emitter DebugGrid from "./NE/BoidsDebugGrid" { }
```

为什么不复用 NeighborGrid3D 的 `NE/NE_DebugGrid.dfe` + `NM/NM_InitializeDebugCells`：那套依赖
`Grid3D_CreateUnitToWorldTransform` 的 UnitToWorld 矩阵，而 Boids 的索引是自算的，引矩阵就多一套口径
（Owner 旋转/缩放非单位值时可视化与实际查询错位）。

模块与材质的通道约定：`Particles.DynamicMaterialParameter.x` = 是否显示（数量 > 0）、`.y` = 数量；
`Particles.Color` = 状态色。`M_BoidsCellCount` 把 `.y` 交给 `DebugScalarValues`（最多 2 位）出字形，
用 `Particles.Color` 当自发光、字形遮罩 × `.x` 当透明度 —— **数字与格子同色**。
（NeighborGrid3D 演示的 `M_Debug_CellText` 把数字颜色写死成红色常数，所以那边数字不随状态变；
需要"数字恒红"时把 `SpriteRenderer Counts` 的 `Material` 换回去即可。）
`In_SpriteScale = 0` 只关掉数字、保留网格。

数字语义 = 该格的**尝试登记数**（`GetParticleNeighborCount`）：引擎 `AddParticle` 先 `InterlockedAdd`
计数、再判有没有空槽，所以这个数**可以超过 `MaxNeighborsPerCell`** —— 超过即"有 boid 没进网格"，
也就是在丢邻居。想让每格显示得更"物理"（封顶在实际写入的槽数）就要改成逐槽扫
`GetParticleNeighbor != -1`，但那样溢出信号就没了。

颜色：**绿 = 正常占用，红 = 超过每格登记上限（溢出，正在丢邻居），暗蓝 = 空格**。
格子色写在模块里（三处颜色字面量就是全部旋钮），数字色跟着它走。

外观：占用格接近满格尺寸、空格缩成小点。若想换成自己的材质，在 `from` 块里整块替换渲染器即可。

## 构建 / 校验

各阶段的模块按 `/Game/Boids/Niagara/NM/...` 被系统引用，所以先建模块再建系统：

```bash
# 数字材质（DreamShader 文本管线；check 只读，compile 落盘 Content/Boids/Material/）
pwsh -File Plugins/DreamShader/.skill/dsc.ps1 check   DreamSource/Shader/Boids/Material/M_BoidsCellCount.dss
pwsh -File Plugins/DreamShader/.skill/dsc.ps1 compile DreamSource/Shader/Boids/Material/M_BoidsCellCount.dss -Force

for m in BoidsAssignSchool BoidsMultiSchoolQuery BoidsSpawnSchool BoidsInitializeGrid BoidsFillGrid BoidsQueryGrid BoidsDebugGrid; do
  pwsh -File Plugins/DreamFX/.skill/dfx.ps1 build "DreamSource/FX/Boids/Niagara/NM/$m.dfm" -Force
done
pwsh -File Plugins/DreamFX/.skill/dfx.ps1 build  DreamSource/FX/Boids/Niagara/NS_Boids.dfs -Force
pwsh -File Plugins/DreamFX/.skill/dfx.ps1 verify DreamSource/FX/Boids/Niagara/NS_Boids.dfs
```

> 本机 `EngineAssociation`（5.8）未写入注册表，`dfx.ps1` 解析不到引擎，需追加
> `-Engine '<引擎根>'`（如 `C:\Program Files\Epic Games\UE_5.8`）或先设 `$env:UE_ENGINE_ROOT`；
> 否则报 `EngineAssociation '5.8' is not registered`。
> **⚠ 系统重建请用 headless `dfx.ps1 build`，不要在编辑器里让 watcher 增量重建。** 2026-10-15 实测：
> 改 `.dfe`（换 `SpriteRenderer.Counts` 的材质）后，编辑器的 watcher 在重建 `NS_Boids` 时崩溃
> （`EXCEPTION_ACCESS_VIOLATION`，栈为 `DreamFXEditor!FNiagaraAdapter::AddUserVariable`
> ← `ApplyPlan` ← `FGenerator::Generate` ← `DreamFXSourceWatcher::DrainQueue`），整个编辑器退出；
> **同一份源码用 `dfx.ps1 build ... -Force` 一次通过**（1 built / 0 error）。所以改系统相关文本后：
> 关掉编辑器 → headless 构建 → 再开编辑器看。编辑 `.dss` 不受影响（DreamShader watcher 只重生成材质，
> 且已落盘的材质会"rebuild and save on disk"）。另外别在 watcher 重建同一批包的同时跑第二个引擎实例
> （`dsc` / `dfx`），两次引擎写同一批 `.uasset` 是另一个已知风险。
>
> `.dfe` 不产资产，没有单独的构建步骤；改它会通过源码依赖图重建引用它的系统（`from` 是拷贝语义，
> 已构建的系统不重建就不会跟着变）。
>
> **构建安全门（两类都会遇到）**：
> 1. 调试网格写 `Particles.DynamicMaterialParameter` 之后，渲染器的材质参数通道变为有效
>    （facts 里 `MaterialParamValidMask` 由 0 变 15）；
> 2. 模块输入若**吃默认值**而调用点没点名（例如 `In_SpriteScale`），一旦资产里的常量与模块默认值不同，
>    就会被判成"源码无法表达的漂移"。
>
> 两者都会让 `build` 报 `DFX8018` 并拒绝保存（"the text does not name this input"）。第 1 类确认
> `Saved/DreamFX/BuildSafety/` 里丢的只有那一条后加 `-Force`；第 2 类更干净的做法是在调用点把该输入
> **显式点名**（本工具里 `In_SpriteScale = 0.6` 就是这么写的）。

