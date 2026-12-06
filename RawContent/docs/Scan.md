# 扫描特效

在已有测试关卡的 World Settings 中将 GameMode Override 设为 `BP_GM_Scan`，并放置一个 `Player Start`。在 PIE 里用 WASD 和鼠标移动，看向有地面和遮挡物的区域，按 E 触发扫描。玩家控制器会创建 `BP_Scan_Post`，负责 Niagara 网格和摄像机的后处理混合。使用现有几何体即可观察淡入、脉冲、遮挡轮廓和淡出。

## 渲染结构

- `BP_PC_Scan` 更新扫描位置和归一化时间。`MPC_Scan` 同时供后处理材质和 `NPC_Scan_Parameter` 使用，保持材质与 Niagara 的中心、网格间距和动画进度一致。
- `NS_Scan_Grid` 有四个 GPU 发射器。点位于格点上，X/Y/Z 线段分别连接相邻格点。Sprite 材质用场景深度区分可见部分和被遮挡部分，用 Custom Stencil 排除玩家。
- `M_Scan_Post` 处理轮廓、网格色和径向扫掠。`MI_Scan_Post_BeforeDOF` 保留原版在景深前合成的设置。项目启用 `r.CustomDepth=3`，供扫描材质读取模板值。

## 重建材质

在项目根目录运行以下命令。按本机安装位置调整 `-Engine`：

```powershell
pwsh -NoProfile -File Plugins/DreamShader/.skill/dsc.ps1 compile -All -Engine 'C:/Program Files/Epic Games/UE_5.8'
```

扫描源位于 `DreamSource/Shader/Scan`。材质、函数和实例生成到原来的 `/Game/Scan` 和 `/Game/Base/Material/MF` 路径，原有 Niagara 和蓝图引用可直接解析。曲线、曲线图集、参数集合和游戏逻辑继续使用原生 Unreal 资产。

当前 DreamFX 导出器会写出 `NPC.NPC_Scan_Parameter.*` 链接，但构建器会以 `DFX4007` 拒绝该命名空间。因此保留原生 `NS_Scan_Grid` 和它的内嵌模块，以维持扫描控制器到 GPU 网格的参数绑定。
