# SpiderWeb V2 · 连续铺网

在内容浏览器搜索 **L_SpiderWebDemo**，或打开
[/Game/SpiderWeb/Maps/L_SpiderWebDemo](../../../Content/SpiderWeb/Maps/L_SpiderWebDemo.umap)。
地图使用自己的 WebDemoGameMode，不修改项目默认地图。打开就能看到静态双网，点击播放开始四连发演示。
所有测试几何体都保存在地图中，可在大纲视图中按编号找到。

| 按键 | 操作 |
| --- | --- |
| 0 | 返回总览 |
| H | 隐藏或显示 DreamGUI 中文操作面板 |
| 1 / 2 / 3 | 前排平地、斜坡、15 级楼梯 |
| 4 / 5 / 6 | 后排立墙、半球、90° 内角 |
| WASD / Q、E | 飞行移动、下降和上升，左 Shift 加速 |
| 右键拖动 / 滚轮 | 转动视角、前后移动 |
| 左键点击 / 按住拖动 | 单发、连发，手动命中会中止自动发射 |
| C / R | 清空所有测试台、重播 |
| V / 空格 | 切换单网与融合、切换慢放并重播（融合 0.5 倍，单网 0.2 倍） |

## 重新构建或独立预览

新克隆先拉取子模块和 Git LFS。关闭编辑器后在项目根目录执行第一条命令，编译 Test_DreamFXEditor，
通过 DreamShader 生成三个 SM6 材质和关卡预览实例，通过 DreamGUI 编译[中文操作面板](../../UI/SpiderWeb/WebGuide.dui)，然后启动示例。日常可直接在编辑器里打开地图，
也可以执行第二条命令。脚本会检查本地生成资产是否过期。

~~~powershell
pwsh -File DreamSource/Shader/SpiderWeb/preview.ps1 -Build
pwsh -File DreamSource/Shader/SpiderWeb/preview.ps1
pwsh -File DreamSource/Shader/SpiderWeb/preview.ps1 -Capture
~~~

第三条命令离屏输出到 Saved/WebGallery/Web0000.png 至 Web0419.png，覆盖同名预览帧。
本机有 ffmpeg 时也会生成 SpiderWebGallery.mp4。总览和六个测试台各录制两秒。
可用 -Engine 指定 UE 安装根目录。

## 编辑测试台

每组可命中的静态网格和一张 DecalActor 共享 WebTarget1 到 WebTarget6 中的一个标签。
移动测试台时一起移动对应贴花。支架和背景不接收贴花。关卡里使用 [MI_WebGallery.dsi](Material/MI_WebGallery.dsi)
显示静态双网，播放时控制器读取每个投射盒的位置、方向和尺寸，隐藏静态预览并在原位播放动态蛛网。
自动发射沿投射方向进行碰撞检测。立墙和半球的动态网半径分别为 178 和 166 cm，其他区域默认 202 cm。
半球使用自上而下的平面投射，越接近轮廓，蛛丝拉伸越明显。

地图本身由 Git LFS 管理。[create_map.py](create_map.py) 是初次制作地图的脚本，仅在独立编辑器中以
-CreateWebMap -ExecutePythonScript=<脚本绝对路径> 运行，已有地图时会退出。日常构建不重写地图。

## V2 融合原理与接入

[M_WebFusion.dss](Material/M_WebFusion.dss) 对应 /Game/SpiderWeb/Material/M_WebFusion。
每个测试台独立使用一张固定贴花和一个动态材质实例。控制器只在新增落点时更新参数，展开由材质时间驱动。
最多保留最近 8 个不同的落点，超过上限移除最早的一处。与任何已有网心相距不足 60 cm 时忽略该次命中。
按住左键时每隔 0.14 秒尝试命中一次。

- [PlaceWeb](../../../Source/Test_DreamFX/SpiderWeb/WebDemoGameMode.cpp) 把世界碰撞点变换到投射盒局部空间。
  贴花 UV0 对应局部 Z、Y。楼梯沿 Z 轴的投射长度需除以投射面与平均坡面夹角的余弦，还原表面距离。
- 在相同的平面坐标系内计算各落点到像素的距离。外圈对带弧度的距离取平滑最小值，形成共享的双线外沿。
  内圈按最近网心分区，主丝在两点的等距线接合。金色端点在网内淡出，蛛丝亮度取最大值，避免重叠累加。
- 距离场直接用材质参数计算，无需 Render Target。每像素开销随有效落点数增加，适用于有限大小的连续表面。
  各测试台独立，跨投射盒的落点不合并。大面积铺网需要另做分块或缓存。

| 参数 | 默认值 | 滑块范围 | 用途 |
| --- | --- | --- | --- |
| Radius | 202 cm | 60–350 | 网心到外围的标称半径 |
| BlendWidth | 0.46 | 0.01–0.7 | 圆滑融合宽度相对于半径的比例 |
| Spokes / Rings | 14 / 6 | 6–24 / 3–10 | 主丝数和环数 |
| Thickness / Sag | 1 / 0.078 | 0.4–3 / 0–0.14 | 线宽倍率和弧线内凹幅度 |
| Silk | (0.095, 0.78, 1, 2.4) | 向量 | 蛛丝线性 RGB 和亮度 |
| Spark | (1, 0.46, 0.072, 4.8) | 向量 | 端点与网心线性 RGB 和亮度 |
| HalfSize | (450, 360, 0, 0) | 向量 | 表面沿 UV 两轴的半长，单位 cm |
| Hit0 到 Hit7 | 首项 (0, 0, -10, 1)，其余全零 | 向量 | XY 为相对投射中心的平面偏移 cm，Z 为命中游戏时间 s，W 为展开时长的倒数，0 禁用 |

## V1 单网与地形投射

- 贴花源 [M_WebDecal.dss](Material/M_WebDecal.dss) 对应 /Game/SpiderWeb/Material/M_WebDecal。
  单独放置贴花时默认显示完整蛛网。测试台源 [M_WebStage.dss](Material/M_WebStage.dss) 对应
  /Game/SpiderWeb/Material/M_WebStage，仅用于本例的网格和刻度，无可调参数。
- 在命中点用 Spawn Decal at Location 生成贴花。普通平面和坡道让贴花的局部 X 轴对准负碰撞法线，
  Decal Size 取 (44, 300, 300) cm。UV0 覆盖投射盒横截面，外沿留少量余量防止截断。
  从贴花创建动态材质实例，将 StartTime 设为当前 Get Game Time in Seconds 即可从中心铺开。
- [WebDemoGameMode.cpp](../../../Source/Test_DreamFX/SpiderWeb/WebDemoGameMode.cpp) 的 PlaceWeb
  根据测试台配置补偿投射长度。楼梯沿 +X 上升，每级进深 60 cm、高 26 cm。
  投射轴与两个面各成 45°，避免垂直投影将立面压缩成一条线。按平均坡度修正投射盒的横截面和深度，
  深度留出引擎最外侧 25% 的衰减区。其他方向的楼梯需同步旋转投射轴和局部坐标系，并按实际尺寸计算坡度。
- 单个贴花会投到盒内所有接收贴花的表面。相邻物体、薄墙、转角和多层楼板需要另做过滤。
  本例不自动识别任意楼梯，不包含弹道或立体蛛丝。

## M_WebDecal 参数

| 参数 | 默认值 | 滑块范围 | 用途 |
| --- | --- | --- | --- |
| Spokes | 16 | 6–32 | 主丝数量，取整 |
| Rings | 7 | 3–14 | 环数，取整 |
| Thickness | 1 | 0.4–3 | 线宽倍率 |
| Sag | 0.084 | 0–0.15 | 弧线内凹幅度 |
| Silk | (0.11, 0.78, 1, 2.4) | 向量 | 蛛丝线性 RGB，A 为亮度 |
| Spark | (1, 0.47, 0.075, 5) | 向量 | 中心与端点线性 RGB，A 为亮度 |
| StartTime | -10 s | -10–600 | 负值显示成品，运行时写入游戏时钟，不受滑块上限限制 |
| Duration | 0.36 s | 0.1–3 | 完整展开时间，慢放为 1.8 s |
