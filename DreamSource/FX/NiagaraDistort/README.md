# Niagara 扰动后处理（Distort Glitch）

角色身上的故障失真效果：Niagara 面片在角色前方用**自定义深度模板**限定范围，再分块偏移**屏幕颜色采样 UV**。角色网格保持原来的姿势。

- 参考 B 站《Niagara 扰动后处理材质》（BV19J1tzAERt，UP 雨寒第九技能）。
- 扰动用面片 UV 生成两层独立流动的矩形块和横向条带，可直接从 DreamShader 源码重建。演示关卡通过 Git LFS 管理。

## 结构

```
角色 --(自定义深度模板=1)--> 遮罩
面片 NS_DistortGlitch --(盖住角色)--> 半透明材质 M_Distort_Sprite
                                       ├─ 面片 UV → 两层块状位移 → 三档 SceneColor 采样
                                       ├─ 比较 CustomDepth 与 SceneDepth，遮挡目标和偏移碎块
                                       ├─ 可见的原始模板与红通道模板取并集，红蓝交集控制三色调
                                       └─ 闪帧 / 色散 / 三色调 / 马赛克 / 颗粒 / 扫描线
```

## 资产

| 源 | 产物 | 作用 |
| :-- | :-- | :-- |
| `DreamSource/Shader/NiagaraDistort/Material/MF/MF_Distort_StencilMask.dss` | `/Game/NiagaraDistort/Material/MF/MF_Distort_StencilMask` | 按 UV 取 CustomStencil 与模板值比较出遮罩 |
| `DreamSource/Shader/NiagaraDistort/Material/MF/MF_Distort_UVOffset.dss` | `/Game/NiagaraDistort/Material/MF/MF_Distort_UVOffset` | 生成错列矩形块和横向条带的 RG 偏移 |
| `DreamSource/Shader/NiagaraDistort/Material/M_Distort_Sprite.dss` | `/Game/NiagaraDistort/Material/M_Distort_Sprite` | 主材质（Surface / Translucent / Unlit / NiagaraSprite） |
| `DreamSource/Shader/NiagaraDistort/Material/MI/MI_Distort_Sprite_Default.dsi` | `/Game/NiagaraDistort/Material/MI/MI_Distort_Sprite_Default` | 默认口味的实例，面片绑的就是它 |
| `DreamSource/Shader/NiagaraDistort/Material/M_Distort_DemoSurface.dss` | `/Game/NiagaraDistort/Material/M_Distort_DemoSurface` | 演示关卡的共用材质，颜色由各网格组件保存 |
| `DreamSource/FX/NiagaraDistort/Niagara/NS_DistortGlitch.dfs` | `/Game/NiagaraDistort/Niagara/NS_DistortGlitch` | 单个常驻 Sprite 粒子，非均匀尺寸 + 相机偏移 |

构建产物一律不进 git（见仓库 AGENTS.md 第 1 条与 .gitignore）。

## 构建

编辑器关掉后依次执行（材质函数要在主材质之前，主材质要在实例之前）：

```powershell
pwsh -NoProfile -File Plugins/DreamShader/.skill/dsc.ps1 compile DreamSource/Shader/NiagaraDistort/Material/MF/MF_Distort_StencilMask.dss -Force
pwsh -NoProfile -File Plugins/DreamShader/.skill/dsc.ps1 compile DreamSource/Shader/NiagaraDistort/Material/MF/MF_Distort_UVOffset.dss -Force
pwsh -NoProfile -File Plugins/DreamShader/.skill/dsc.ps1 compile DreamSource/Shader/NiagaraDistort/Material/M_Distort_Sprite.dss -Force
pwsh -NoProfile -File Plugins/DreamShader/.skill/dsc.ps1 compile DreamSource/Shader/NiagaraDistort/Material/MI/MI_Distort_Sprite_Default.dsi -Force
pwsh -NoProfile -File Plugins/DreamShader/.skill/dsc.ps1 compile DreamSource/Shader/NiagaraDistort/Material/M_Distort_DemoSurface.dss -Force
pwsh -NoProfile -File Plugins/DreamFX/.skill/dfx.ps1 build DreamSource/FX/NiagaraDistort/Niagara/NS_DistortGlitch.dfs -Force
```

## 参数（材质实例上）

| 分组 | 参数 | 默认 | 作用 |
| :-- | :-- | :-- | :-- |
| 00 总体 | `StencilIndex` | 1 | 必须和角色上的"自定义深度-模板值"一致，不一致什么都看不到 |
| 00 总体 | `Fps` | 20 | 扰动时间的量化帧率 |
| 00 总体 | `DepthBias` | 1 cm | 线性深度比较容差，防止目标轮廓因微小深度误差出现断点 |
| 01 闪帧 | `FlickerFreq` / `FlickerAmount` | 5 / 0.8 | 随机爆发的更新频率及其对位移和亮度的影响 |
| 01 闪帧 | `FlickerMin` / `FlickerMax` | 0.8 / 1.8 | 两路模板重叠区域在爆发时的亮度倍数范围 |
| 02 扰动 | `DistortStrength` | 0.035 | 屏幕空间位移量（UV 单位） |
| 02 扰动 | `Tiling` / `FlowSpeed` / `FlowX` / `FlowY` | 4.5 / 0.18 / 1 / 0.25 | 面片上的块密度、流速和主层流动方向 |
| 02 扰动 | `DetailWeight` / `Layer2Weight` | 0.55 / 0.5 | 横向条带与第二层扰动的权重 |
| 03 色散 | `DispersionStrength` | 0.6 | RGB 分离：0 最强、1 没有 |
| 04 三色调 | `UseTriTone` / `TriMix` / 三个颜色 | true / 0.4 | 用偏移后的亮度做暗、中、亮三色重构，红蓝模板交集处应用 |
| 05 马赛克 | `UseMosaic` / `MosaicCount` / `ScreenAspect` | false / 300 / 0 | 量化三路颜色采样的基准 UV；宽高比为 0 时按实际视口保持方形像素块 |
| 06 颗粒 | `GrainStrength` / `GrainSize` | 0.16 / 2 | 随量化帧变化的像素颗粒 |
| 07 扫描线 | `ScanLineCount` / `ScanLineSharpness` / `ScanSpeed` / `ScanLineFloor` | 200 / 0.4 / 3 / 0.82 | 叠在重叠区域的低对比度扫描线 |

面片尺寸写在 `.dfs` 的 `SpriteSize = (240, 230)`。系统参数 `CameraPush`（默认 60 cm）通过 `Particles.DynamicMaterialParameter.x` 传给材质，控制面片朝相机偏移的最大距离。材质在 `WorldPositionOffset` 中按当前视图的中心视深限制偏移。正对面片时，距离超过 80 cm 保留完整偏移，20～80 cm 逐渐减小偏移，20 cm 以内停止推进。面片本身进入近裁剪面（项目默认 10 cm）时仍会被裁掉。

## 在编辑器里验证

构建后打开 `/Game/NiagaraDistort/Map/L_NiagaraDistortDemo` 并点击 **Play**。关卡会自动切到演示摄像机，机器人网格已设置模板值 1。

1. 项目设置 → 渲染 → 后期处理 → **自定义深度-模板通道 = 已启用并带模板**（本仓库 `r.CustomDepth=3` 已配好）。
2. 选中要被效果覆盖的角色：细节面板勾 **渲染自定义深度通道**，**自定义深度模板值 = 1**。
3. 把 `NS_DistortGlitch` 拖到角色正前方，让它盖住角色；不够大就改系统上的面片尺寸或缩放 Actor。
4. 材质实例 `MI_Distort_Sprite_Default` 上调参数：先确认 `StencilIndex = 1` 能看到扭曲，再往上叠色散/三色调/马赛克。
5. 面片要**不写深度、不受光照**——已经写在材质 pragma 里（`bDisableDepthTest`、`Unlit`、`Translucent`）。

## 已知限制

- **摄像机依赖**：位移图案跟随面片，但颜色来自当前摄像机画面，取样内容随构图和背景变化。
- **前景遮挡**：原始位置、颜色采样位置和碎块落点都按场景深度过滤。只有写入场景深度的表面能挡住此效果。
- **面片边缘**：扰动超出面片覆盖范围的部分会被裁掉；材质里用 `max(原遮罩, 扰动后遮罩)` 补洞，但补出来的地方采样的是偏移后的颜色，边缘处会有轻微色偏（与原教程一致）。
- **Niagara 只控制面片**：视觉参数全在材质实例上；要让特效跟着角色走，把系统挂到角色身上（`LocalSpace` 已开）。

## 验证记录

在 UE 5.8 的 PIE 中验证了默认实例的块状撕裂、轮廓色散和爆发节奏。另用粗马赛克及零位移验证了三路颜色采样的像素对齐。
在无遮挡、墙沿半遮挡、完全遮挡三种情况下对比了开启与关闭效果的画面。前景墙挡住遮挡侧的撕裂和色散，角色可见侧仍保留效果。
在演示关卡中用透视相机沿 +X 正对面片中心 `(0, 0, 122)`，分别在 70.1、70、69.9、50、40 cm 处捕获画面，确认跨过原来的 70 cm 临界点后仍有扰动。另检查了斜视近景和 378 cm 远景。
