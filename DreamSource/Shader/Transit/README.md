# Grid Dive · 进入虚拟世界

## 预览

构建 Test_DreamFXEditor 后，在 PIE 控制台执行 `Transit.GridDive`。该命令仅用于非 Shipping 游戏世界，临时生成一个 Actor，播放一次后自行销毁。也可以把 C++ 类 GridDive 放到关卡中，默认在 BeginPlay 自动播放。无需改动 GameMode、玩家控制器或输入映射。

## 接入

关闭 Auto Play 后由蓝图调用 Play Dive，返回 true 表示已开始。使用第一位本地玩家，播放中重复调用返回 false。Stop Dive 立即取消播放并移除镜头修饰器、碎片和遮罩。正常播完触发 On Finished。请勿同时启动多个实例。

| 默认时间 | 画面与事件 |
| --- | --- |
| 0–0.68 秒 | 画面边缘分块消隐，三维碎片迎面掠过。视野逐渐拓宽。 |
| 0.68–1.60 秒 | 八边形网格隧道遮住场景。在 1.1 秒触发 On Covered，可切换镜头或显示已加载的目标场景。 |
| 1.60–2.20 秒 | 从中心向外揭开目标场景，视角恢复。 |

Duration 控制总秒数，默认 2.2，最小 0.1。FOV Boost 默认 22 度，建议 0–45 度。摄像机需允许 Camera Modifier 生效。切场逻辑由关卡绑定 On Covered，直接 Open Level 会销毁当前关卡 Actor。未绑定时回到原场景。

UI 材质的 Progress 和粒子系统的 User.Progress 均从 0 线性推进至 1，默认 0。Aspect 默认 1.777778，建议 0.4–4，自动取玩家视口宽高比。UI 层用分块透明度模拟数字化剥离，三维碎片由独立 Niagara 网格生成。

## 从源码构建

在项目根目录关闭编辑器后执行。先生成材质再构建粒子系统。生成资产位于 /Game/Transit，不提交到 Git。

```powershell
pwsh -NoProfile -File Plugins/DreamShader/.skill/dsc.ps1 compile DreamSource/Shader/Transit/Material/M_GridDive.dss -Force
pwsh -NoProfile -File Plugins/DreamShader/.skill/dsc.ps1 compile DreamSource/Shader/Transit/Material/M_DiveShard.dss -Force
pwsh -NoProfile -File Plugins/DreamFX/.skill/dfx.ps1 build DreamSource/FX/Transit/Niagara/NS_DiveShards.dfs -Force
```
