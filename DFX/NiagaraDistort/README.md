# Niagara 扰动后处理（Distort Glitch）

角色身上的"闪烁失真"效果：一块 Niagara 面片贴在角色前面，用后处理材质按**自定义深度模板**把角色抠成遮罩，
再对**屏幕空间的颜色采样 UV** 做扰动。模型一动不动，变的只有采样位置。

- 参考：B 站《Niagara 扰动后处理材质》（BV19J1tzAERt，UP 雨寒第九技能，6P），这里是它的 DreamShader + DreamFX 等价实现。
- 不用任何贴图素材：扰动场是材质里程序化算的值噪声，没有二进制资产、没有 LFS。

## 结构

```
角色 --(自定义深度模板=1)--> 遮罩
面片 NS_DistortGlitch --(盖住角色)--> 后处理材质 M_Distort_Sprite
                                       ├─ 屏幕 UV + 扰动  →  SceneColor(UV)          // 屏幕颜色
                                       ├─ 遮罩 = max( stencil(UV), stencil(扰动后 UV) )  // 补洞
                                       └─ 闪帧 / 色散 / 三色调 / 马赛克 / 颗粒 / 扫描线
```

## 资产

| 源 | 产物 | 作用 |
| :-- | :-- | :-- |
| `DreamSource/Shader/NiagaraDistort/Material/MF/MF_Distort_StencilMask.dss` | `/Game/NiagaraDistort/Material/MF/MF_Distort_StencilMask` | 按 UV 取 CustomStencil 与模板值比较出遮罩 |
| `DreamSource/Shader/NiagaraDistort/Material/MF/MF_Distort_UVOffset.dss` | `/Game/NiagaraDistort/Material/MF/MF_Distort_UVOffset` | 两层值噪声合成 RG 偏移 |
| `DreamSource/Shader/NiagaraDistort/Material/M_Distort_Sprite.dss` | `/Game/NiagaraDistort/Material/M_Distort_Sprite` | 主材质（Surface / Translucent / Unlit / NiagaraSprite） |
| `DreamSource/Shader/NiagaraDistort/Material/MI/MI_Distort_Sprite_Default.dsi` | `/Game/NiagaraDistort/Material/MI/MI_Distort_Sprite_Default` | 默认口味的实例，面片绑的就是它 |
| `DreamSource/Shader/NiagaraDistort/Material/M_Distort_DemoSurface.dss` | `/Game/NiagaraDistort/Material/M_Distort_DemoSurface` | 演示关卡的共用材质，颜色由各网格组件保存 |
| `DFX/NiagaraDistort/Niagara/NS_DistortGlitch.dfs` | `/Game/NiagaraDistort/Niagara/NS_DistortGlitch` | 单个常驻 Sprite 粒子，非均匀尺寸 + 相机偏移 |

构建产物一律不进 git（见仓库 AGENTS.md 第 1 条与 .gitignore）。

## 构建

编辑器关掉后依次执行（材质函数要在主材质之前，主材质要在实例之前）：

```powershell
pwsh -NoProfile -File Plugins/DreamShader/.skill/dsc.ps1 compile DreamSource/Shader/NiagaraDistort/Material/MF/MF_Distort_StencilMask.dss -Force
pwsh -NoProfile -File Plugins/DreamShader/.skill/dsc.ps1 compile DreamSource/Shader/NiagaraDistort/Material/MF/MF_Distort_UVOffset.dss -Force
pwsh -NoProfile -File Plugins/DreamShader/.skill/dsc.ps1 compile DreamSource/Shader/NiagaraDistort/Material/M_Distort_Sprite.dss -Force
pwsh -NoProfile -File Plugins/DreamShader/.skill/dsc.ps1 compile DreamSource/Shader/NiagaraDistort/Material/MI/MI_Distort_Sprite_Default.dsi -Force
pwsh -NoProfile -File Plugins/DreamShader/.skill/dsc.ps1 compile DreamSource/Shader/NiagaraDistort/Material/M_Distort_DemoSurface.dss -Force
pwsh -NoProfile -File Plugins/DreamFX/.skill/dfx.ps1 build DFX/NiagaraDistort/Niagara/NS_DistortGlitch.dfs -Force
```

## 参数（材质实例上）

| 分组 | 参数 | 默认 | 作用 |
| :-- | :-- | :-- | :-- |
| 00 总体 | `StencilIndex` | 1 | 必须和角色上的"自定义深度-模板值"一致，不一致什么都看不到 |
| 00 总体 | `Fps` | 20 | 时间量化帧率；越小越卡，超过 30 人眼看不出来 |
| 01 闪帧 | `FlickerFreq` / `FlickerAmount` | 2.5 / 0.45 | 扰动强度随时间起伏的频率与幅度 |
| 01 闪帧 | `FlickerMin` / `FlickerMax` | 0.8 / 1.8 | 随机闪白下限/上限；1.8 才亮得出来 |
| 02 扰动 | `DistortStrength` | 0.02 | 屏幕空间扰动量（UV 单位），0.02 起步，大了糊 |
| 02 扰动 | `Tiling` / `FlowSpeed` / `FlowX` / `FlowY` | 4 / 0.35 / 1 / 0.25 | 噪声密度与自身流动 |
| 02 扰动 | `DetailWeight` / `Layer2Weight` | 0.35 / 0.6 | 细节层与第二层扰动的权重 |
| 03 色散 | `DispersionStrength` | 0.6 | RGB 分离：0 最强、1 没有 |
| 04 三色调 | `UseTriTone` / `TriMix` / 三个颜色 | true / 0.25 | 去饱和后按暗/中/亮三色重构，只作用在角色本体 |
| 05 马赛克 | `UseMosaic` / `MosaicCount` / `ScreenAspect` | false / 300 / 1.7778 | 块状像素化；宽高比用来把块修成正方形 |
| 06 颗粒 | `GrainStrength` / `GrainSize` | 0.35 / 2 | 像素级噪点 |
| 07 扫描线 | `ScanLineCount` / `ScanLineSharpness` / `ScanSpeed` / `ScanLineFloor` | 200 / 0.4 / 3 / 0.5 | 百叶窗条纹 |

面片尺寸写在 `.dfs` 的 `SpriteSize = (240, 230)`，向前推的距离是系统参数 `CameraPush`（默认 60）。

## 在编辑器里验证

构建后打开 `/Game/NiagaraDistort/Map/L_NiagaraDistortDemo` 并点击 **Play**。关卡会自动切到演示摄像机，机器人网格已设置模板值 1。

1. 项目设置 → 渲染 → 后期处理 → **自定义深度-模板通道 = 已启用并带模板**（本仓库 `r.CustomDepth=3` 已配好）。
2. 选中要被效果覆盖的角色：细节面板勾 **渲染自定义深度通道**，**自定义深度模板值 = 1**。
3. 把 `NS_DistortGlitch` 拖到角色正前方，让它盖住角色；不够大就改系统上的面片尺寸或缩放 Actor。
4. 材质实例 `MI_Distort_Sprite_Default` 上调参数：先确认 `StencilIndex = 1` 能看到扭曲，再往上叠色散/三色调/马赛克。
5. 面片要**不写深度、不受光照**——已经写在材质 pragma 里（`bDisableDepthTest`、`Unlit`、`Translucent`）。

## 已知限制

- **屏幕空间成立**：转视角后画面的"扭"会跟着屏幕走，这是这类效果的本性，不是 bug。
- **面片边缘**：扰动超出面片覆盖范围的部分会被裁掉；材质里用 `max(原遮罩, 扰动后遮罩)` 补洞，但补出来的地方采样的是偏移后的颜色，边缘处会有轻微色偏（与原教程一致）。
- **Niagara 只控制面片**：视觉参数全在材质实例上；要让特效跟着角色走，把系统挂到角色身上（`LocalSpace` 已开）。

## 验证记录

在 UE 5.8 的 PIE 中用同一机位对比了模板关闭和模板值为 1 的画面。默认实例能在标记物体的轮廓上显示失真、色散和动态扫描线。
