# GPUProceduralFur · 交互绒狐

[绒狐 · 柔丝参考](https://tateach.com/detail.html?id=groom-fur&from=all)。UE 5.8 中打开 `/Game/GPUProceduralFur/Maps/L_GPUProceduralFurDemo`，点击播放即可体验。单独使用绒狐时，将 `/Game/GPUProceduralFur/Niagara/NS_GPUProceduralFur` 拖入其他关卡。角色面朝局部 +Y，头部底模宽约 115 cm。建议单位缩放。系统包含头部、眨眼的双眼、动态毛发。演示地图包含月池浮台、夜景、固定曝光、交互碰撞网格和环绕相机。地图单独使用 FoxDemoGameMode，控制器负责悬浮、拾取和镜头控制，无需执行 Python 脚本。

## 一键打包 Windows 版

保存修改后，按目标机器选择双击入口。

| 版本 | 双击入口 | 适用范围 |
| --- | --- | --- |
| 完整版 | [绒狐一键打包-完整版.cmd](绒狐一键打包-完整版.cmd) | 保留项目默认的图形接口和插件设置 |
| 轻量版 | [绒狐一键打包-轻量版.cmd](绒狐一键打包-轻量版.cmd) | Windows x64，需支持 DX12 和 SM6，无 DX11 回退 |

轻量版仅在打包副本中关闭路径追踪及其神经网络降噪插件，保留实时光追、Lumen、阴影、毛发密度和交互逻辑。它提高 Oodle 和 ZIP 压缩等级，保留 x64 运行库安装程序，省去 ARM64 安装程序。使用命令行时在下方命令末尾追加 `-Lite` 即可。轻量版输出目录带 `-Lite` 后缀，分享文件为 `FurDemo-Win64-Lite.zip`。

需要 PowerShell 7、UE 5.8、Win64 C++ 编译工具、递归子模块和 Git LFS 原文件。首次编译插件耗时较长，后续会复用编译缓存。若 UE 安装在其他位置，可设置 `UE_ENGINE_ROOT`，或在项目根目录运行：

```powershell
pwsh -NoProfile -File DreamSource/FX/GPUProceduralFur/PackageFurDemo.ps1 -Engine "D:/Epic Games/UE_5.8"
```

脚本在 `Saved/FurPackage/Project` 中同步源码、原始网格和纹理以及已保存的地图，调用本目录的 `build.ps1` 重建材质、Niagara 和面板，再用磁盘缓存打包 Win64 Shipping。原工程默认地图保持不变。临时副本下的输入目录会被镜像同步，请在原工程中修改源文件。如果增加了示例目录之外的项目资源依赖，请同步更新脚本的复制范围。

打包时五份材质共用一次 UE 启动。副本内的 `build.ps1 -IsolatedShaders` 先核对源文件范围，再调用 `DreamShader check -All -Shaders -Platform=SM6 -Force` 生成并验证材质。新增材质时也要更新 `build.ps1` 的材质列表。直接在完整工程运行 `build.ps1` 时保留单文件模式，以免重建其他示例。

成功后打开 `Saved/FurPackage/Output/<日期-时间>/`，本机运行 `FurDemo/FurDemo.exe`，分享用 `FurDemo-Win64.zip`。解压时保留完整目录。每次打包保留独立输出，失败可查看 `Saved/FurPackage/package-<日期-时间>.log`。

## 重建和预览

只使用 Niagara 系统时，按[工程首次构建说明](../../../README.md#首次构建)执行全量强制构建即可。它会自动生成缺失的 `SM_FurPatch`，从 Git LFS 原文件导入缺失的 `SM_FoxHead` 和 `T_FoxStrands`，并补齐系统引用的三份材质。单独编译 `.dfs` 前需先备好这些依赖。

体验完整演示时，准备好 Git LFS、递归子模块和 Test_DreamFXEditor（Development Editor / Win64），关闭编辑器，在项目根目录使用 PowerShell 7 执行以下命令。地图随仓库保存，build.ps1 不覆盖关卡。非默认安装路径使用 `-Engine` 指定包含 Engine 子目录的 UE 安装根目录。

```powershell
pwsh -NoProfile -File DreamSource/FX/GPUProceduralFur/build.ps1
pwsh -NoProfile -File DreamSource/FX/GPUProceduralFur/preview.ps1
```

本目录的 build.ps1 会重新生成 32 根条带的共享网格、导入 FBX 和数据纹理，用 DreamShader 检查并编译包含月池和夜景在内的五份材质、验证 SM6，再用 DreamFX 构建模块与系统并运行漂移验证。最后通过 DreamUICompileWidgets 按清单生成 `/Game/GPUProceduralFur/UI/WBP_FoxPanel`。生成的资产均位于 `Content/GPUProceduralFur` 并由 Git 忽略。

第二条命令是可选的快捷入口，启动独立编辑器并进入已保存演示关卡的 PIE。通过脚本启动时，结束 PIE 后预览退出。

## DreamGUI 面板

界面源文件位于 `DreamSource/UI/GPUProceduralFur/FoxPanel.dui`。左上提示随模式更新，右上切换镜头与重置，底部切换工具或触发阵风。抚摸命中时圆环标记落点，划风时光点沿拖动路径渐隐。标记不参与点击检测。面板由演示关卡的控制器加载，其他关卡单独放置 Niagara 系统不会显示面板。只修改界面时，可在关闭编辑器后单独编译。

```powershell
pwsh -NoProfile -File Plugins/DreamGUI/.skill/dui.ps1 compile DreamSource/UI/GPUProceduralFur/FoxPanel.dui
```

## 交互

| 操作 | 反馈 |
|---|---|
| 默认触摸模式 | 在绒狐上按住左键压毛，慢拖梳理并微笑，快拖眯眼。离开轮廓后松毛，划回继续梳理。空白处起拖则环绕 |
| T / W | 分别切换触摸和划风模式，再按同一键回到环绕。Shift + 左键可临时抚摸 |
| 划风模式左拖 / B | 沿屏幕拖动方向吹风，或随机从左、右吹一次。毛尖和身体随风摆动，松开后衰减 |
| 右键拖动 / 滚轮 | 平移 / 缩放 |
| 1 / 2 / 3 | 正面 / 耳朵 / 脸部，拖动或滚轮可中断过渡 |
| I / 设置 | 展开或收起配色和密度。切色保留动态，切密度重新生成毛簇。毛流视图用 RGB 显示局部切向 |
| H | 显示或隐藏界面 |
| R / Home | 恢复正面、紫罗兰、标准档与触摸模式，重置动态效果 |

运行 `preview.ps1 -Capture` 可在后台 PIE 按按钮中心坐标回放 DreamGUI 点击和场景拖动，检查按压、表情、风强、配色和密度，在 Saved 下生成 FoxBlow、FoxIdle、FoxHold、FoxBrush、FoxWind、FoxSide、FoxEar、FoxFace、FoxAmber、FoxRose、FoxIce、FoxTangent、FoxRestored 截图。回放绕过物理键鼠，使用与手动操作相同的拾取和响应逻辑。

使用 `pwsh -NoProfile -File DreamSource/FX/GPUProceduralFur/preview.ps1 -NativeCapture` 可按实时视口分辨率回放同一套 13 个状态。截图保存在 `Saved/FoxNative`，重复运行会覆盖同名图。检查毛尖的时间抖动覆盖时用此模式，检查高分辨率静态细节时用 `-Capture`。阵风方向随机，比较眼形时要考虑头部倾斜方向。

## 运行时接口

| User 参数 | 默认值 | 用法 |
|---|---|---|
| GuideCount | 8192 | 1 至 16407，修改后重置系统。轻量、标准、精细分别用 5469、8192、16384 个毛簇 |
| Palette | 0 | 0 紫罗兰，1 橘狐，2 玫粉，3 冰蓝，4 毛流诊断 |
| Wind | (0.085,0,0) | 局部风向及强度，零向量关风 |
| BrushCenter | (0,41,0) | 局部触点，单位 cm |
| BrushNormal | (0,1,0) | 局部接触法线 |
| Inertia | (0,0,0) | 身体移动带来的局部毛发滞后 |
| Gust | 0 | 阵风扰动强度，与 Wind 方向配合 |
| Expression | (0,0,0) | 微笑、眯眼、惊喜权重，合计不超过 1 |
| Radius | 28 | 触摸半径，单位 cm。演示控制器覆盖为 35 |
| Pressure | 0 | 0 松开，1 按压 |
| Stroke | (1,0,0) | 局部梳理方向和强度 |
| FoxAtlas | T_FoxStrands | 与材质共享的曲线数据，必须匹配相同的 FBX |

游戏中可以参照 Source/Test_DreamFX/GPUProceduralFur/FoxDemoGameMode.cpp 在同一变换下放置隐藏的 SM_FoxHead，打开复杂碰撞查询，命中点逆变换到 Niagara 组件局部空间后传给 BrushCenter。将相邻触点差投影到表面切平面并平滑，得到 Stroke。指针停住时停止梳理，跨越 28 cm 以上时重新起笔，演示控制器给短触保留约 0.18 秒的按压，松手后 Pressure 以 0.30 秒时间常数衰减到零。独立使用系统时，静按请显式传入零向量 Stroke。

FurBend 把触点周围的目标方向转向接触切平面的径向，拖动时叠加切向梳理。半径约 53% 处抬起毛束，表现外圈堆积。DynamicMaterialParameter1.w 初值为 1，受压时平滑降低，材质据此让毛干提前弯折、减弱静态聚拢并增加毛根遮蔽。

## 数据和着色

- `RawContent/GPUProceduralFur` 包含 Blender 5.2.2 源文件 Fox.blend、头部和双眼的 SM_FoxHead.fbx、T_FoxStrands.tga。FBX 以 0.5 比例导入，材质槽依次为眼睛和头部。头部 16,576 个四边面，FurUV 对应三组可梳理的 Hair Curves。
- 烘焙脚本根据根位置递归分组，每簇最多 32 根。整簇打乱顺序，便于降密度时保持覆盖。1024 × 2048 RGBA8 数据纹理约占 8 MiB，线性、无压缩、无 mip。按零起始行号，0–17 行保存小束中心与方向，18–23 行保存向大束引导线靠拢的横向偏移（RGB，每厘米 8 级，128 为零）和同束共享强度（A），从第 32 行起存每根毛的 5 个控制点。坐标高低字节拆分，Alpha 分别存毛色类别和长度。不要开启 sRGB 或纹理压缩。
- FurSeed 读取中心与静止方向。Color.rg 编码实例编号，b 编码配色，DynamicMaterialParameter.xyz 存弹簧弯曲量，w 存宽度补偿。DynamicMaterialParameter1.xyz 传递解码后的局部簇中心，省去材质逐顶点重复读取中心。FurBend 以每帧固定目标解析积分阻尼弹簧，单帧最多推进 0.1 秒，毛根固定。M_FurRibbon 用 WPO 重建四段视向条带。原始 5,469 簇对应 175,000 根烘焙曲线。增加的簇循环读取曲线，共用原始毛根，以实例编号控制发梢偏移与卷曲，随密度补偿条带宽度。按当前图集扣除末组空槽，轻量、标准和精细档分别绘制 175,000、262,128 和 524,264 根。精细档的几何开销约为标准档两倍。材质按相邻两点的变形位置求分段切线，通过 VertexInterpolator 送至像素着色和毛流视图。下颌及耳缘的渐变在静止空间计算，避免梳理时变色。
- 各簇共享弯曲状态，未做逐段碰撞、发丝间碰撞或 OIT。预览夜景使用程序化天空材质。模型使用局部空间，侧风过强时短毛可能穿插。

## 调整毛发外观

`M_FurRibbon.dss` 使用 Masked 和 DitherOpacityMask。条带宽度与毛尖覆盖共同渐隐，建议配合 TSR 或 TAA。无时间累积时抖动会更明显。毛色、簇中心和弯曲数据必须由匹配的 Niagara 系统提供，更新时同时构建材质与系统。

| 材质参数 | 默认值 | 含义 |
|---|---:|---|
| HalfWidthCm | 0.099 | 基础半宽，叠加各档密度补偿 |
| TipSoftness | 0.74 | 条带后段渐隐强度，0 关闭覆盖衰减，几何宽度仍逐渐收尖 |
| BrowSweep | 0.56 | 在双眼之间用弧形梳向缓和放射状毛流，0 保留原始分缝 |
| Clump | 0.34 | 单根毛沿小束轴收拢的强度，毛根固定 |
| LockGather | 0.58 | 相邻小束向共同引导线弯曲的强度，设为 0 可单看小束 |
| Frizz | 0.066 | 逐根稳定的弯曲变化和末段卷曲 |
| Flyaway | 0.024 | 不聚拢、保留较长毛尖的比例 |
| ClusterAO | 0.38 | 依据根梢位置和簇轴夹角估算的遮蔽强度 |
| Transmission | 0.84 | 逆光轮廓的近似透射强度 |

烘焙时以小束根位置和初始方向（按 10 cm 加权）聚类，迭代 6 次得到 240 组大束。材质每个顶点多读一次现有图集，将横向偏移按毛长和根梢位置施加到弯曲量。散毛不参与收拢，白毛和耳内毛减弱收拢。不同密度的伴生毛共享同一分缝，大束不新增 Niagara 粒子。旧版图集的偏移编码比例不同，更新已有工程需运行 build.ps1 重新导入 T_FoxStrands.tga 并构建材质和 Niagara 系统。

## 修改 Blender 毛发

保持 Violet、Vanilla、Rose 三组曲线、总数 175,000、每根 5 个点及底模坐标系。保存 Fox.blend 后执行下列命令，再运行 build.ps1。若改了底模，需同时更新 FBX。

```powershell
blender -b --factory-startup --python-exit-code 1 -P DreamSource/FX/GPUProceduralFur/bake_fox.py
```

`fox.py` 是初始建模脚本，运行会覆盖 .blend 和 .fbx，并在 Saved 输出 FoxFront.png 和 FoxAngle.png。手工梳理后请先另存副本。
