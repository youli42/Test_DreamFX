# AGENTS.md —— 本仓库的 Agent 与协作者约定

## 特效与材质开发

- 新增或修改 Niagara 特效时，使用 **DreamFX** 插件。用 DreamFXLang 编写或更新系统（`.dfs`）、发射器（`.dfe`）和模块（`.dfm`），再通过插件构建受影响的系统。
- 新增或修改 Shader 材质时，使用 **DreamShader** 插件。用 DreamShaderLang 编写或更新材质、材质函数（`.dss`）或材质实例（`.dsi`），再通过插件检查并编译对应源文件。

## 1. 可以从文本编译出来的 uasset 不进入 git 管理

**凡是可以由 DreamFXLang 文本源（`DreamSource/FX/**/*.dfs`，以及生成模块的 `.dfm`）编译出来的 `.uasset`，一律不纳入 git 管理。**

理由：文本源是唯一真源，资产是 `dfx.ps1 build` 的产物，随时可由文本重建；把产物入库会让同一次改动产生两份需要保持同步的副本（编辑器手改、构建重写、合并冲突），并让仓库体积随每次构建增长。

具体要求：

- 不要 `git add` 这类资产，也不要以「让克隆后开箱即用」为由把它们提交回来；
- 新增文本源时，同时在 `.gitignore` 里排除它的输出路径，避免产物被顺手提交；
- 已经入库的这类资产，应连同 `.gitignore` 规则一起在**同一次提交**里删除；
- `.dfe` 是例外——它自身不生成任何资产（DFX5097），只被系统以 `from` 语句引用，因此没有需要排除的产物。

### 已排除的路径

```
/Content/NeighborGrid3D/NS/*.uasset      NS_NeighborGrid3D、NS_NeighborGrid3D_Out、NS_NeighborGrid3D_Show、
                                         NS_WhatsNeighborGrid、FX_Syst_NeighborGrid3D
/Content/NeighborGrid3D/NS/Scripts/      4 个脚本（UpdateHit / QueryGrid / FX_Syst_QueryGrid / IntByTIme）
/Content/Shared/NeighborGrid/Scripts/    2 个共享模块（InitializeGrid / FillGridModule，2026-10-10 自 NeighborGrid3D 迁入）
/Content/Samples/Niagara/*.uasset        NS_HelloBurst、NS_CurlSmokeWisp、NS_MagicFountain
/Content/Decompiled/                     旧的反编译镜像位置（已废弃）
```

`Content/NeighborGrid3D/NS/Scripts/` 中另有四个没有 `.dfm` 源的手工脚本图，供 `NS_WhatsNeighborGrid` 引用。它们通过 Git LFS 保存，详见 [NeighborGrid3D 构建说明](DreamSource/FX/NeighborGrid3D/README.md)。

### 预期后果

克隆本仓库后，上述路径下的生成资产并不存在，引用它们的
`Content/NeighborGrid3D/Maps/LE_NeighborGrid3D.umap`、`Content/Samples/Map/L_NiagaraShowcase.umap`、
`Content/NeighborGrid3D/BP/BP_SpawnNiagara.uasset` 等会显示资产缺失。

这是预期状态。全新克隆先按[首次构建说明](README.md#首次构建)拉取递归子模块和 Git LFS 文件，关闭编辑器并编译 UE 5.8 的 `Test_DreamFXEditor`。然后在工程根目录执行以下命令，自动补齐缺失的网格、纹理和材质并构建 Niagara 资产。

```powershell
pwsh -File Plugins/DreamFX/.skill/dfx.ps1 build -All -Force
```

构建前请关闭编辑器：两个进程同时写同一个包会静默互相覆盖。

同理，`dfx.ps1 verify` 的漂移门在全新克隆上会先报错，因为它需要资产存在才能与源对比——先 `build`，再 `verify`。

## 2. 提交要求：Commit 信息精简且带单号

提交信息以 `#<issue 号>` 开头，格式为 `#12 type(scope): 摘要`：

```
#6 feat(Boids): 边界支持 Sphere/Box 可选
#2 fix(Boids): 软边界回收替代硬阈值，消除贴壳切向环流
```

具体要求：

- 单号写在**最前面**，`type(scope)` 与摘要跟在后面；
- 一次提交一般只附加一个单号；确实横跨多个 issue 时拆成多次提交；
- 同步插件版本等日常操作无需单号；没有对应 issue 时向用户说明。
