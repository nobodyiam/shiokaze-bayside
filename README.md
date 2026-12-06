# 潮风湾岸 / SHIOKAZE BAYSIDE RUN · v0.5

一段虚构的港湾夜间高速，不是原作移植。目标：可以全程踩着油门，靠变道超车，在撞上之前用手感把那几厘米留出来。

## 车库

| 车位 | 车型 | 外观 |
| --- | --- | --- |
| 1 · 恶魔 Z | 日产 Fairlady Z（S30） | 午夜蓝长车头、内凹圆灯、翼子板后视镜和八辐深唇轮圈 |
| 2 · 黑鸟 | 保时捷 911 Turbo 3.6（964） | 黑色宽体、金色轮心、贯穿式红色尾灯和固定式 Turbo 尾翼 |
| 3 · 零奈的白色 R32 | 日产 Skyline GT-R（BNR32） | 白色双门车身、矩形前灯、四圆尾灯和双支座尾翼 |

三辆车各有独立的 Blender 模型，沿用原车位的街机驾驶参数。车库按 **V** 看车头和车尾，驾驶时按 **C** 切换镜头。

## 下载桌面版

在 [GitHub Releases](https://github.com/nobodyiam/shiokaze-bayside/releases) 选择对应系统的 ZIP，完整解压后运行游戏。macOS 包适用于 Apple 芯片和 Intel Mac，打开 `Shiokaze-Bayside.app` 即可。Windows x64 打开 `Shiokaze-Bayside.exe`，同目录的 PCK 和 DLL 是游戏运行文件。macOS 版本使用临时签名，首次打开可能需要在「系统设置 → 隐私与安全性」中确认。

发布 GitHub Release 会触发 **Desktop release** 工作流。它使用标签中的游戏源码导出两份游戏包，在 macOS 和 Windows 上分别验证启动，再把 ZIP 附到该 Release。已有 Release 可以在 Actions 中手动选择相同标签重新构建。

## 在 Godot 编辑器里运行

1. 解压，打开 [Godot 4 macOS 标准版](https://godotengine.org/download/osx/)（不需要 .NET；测试版本 Godot 4.7.2）。
2. 在项目管理器选择 **Import / 导入**，打开解压目录里的 `Shiokaze-Bayside/project.godot`。
3. 在编辑器右上角点 **▶ 运行项目**（F5），选车后按 Enter。

| 动作 | 按键 |
| --- | --- |
| 选车 / 开跑 | 1 / 2 / 3、Enter，或用鼠标点菜单 |
| 油门 / 刹车 | W / S 或 ↑ / ↓；空格也可刹车 |
| 改变行车线 | A / D 或 ← / → |
| 追尾 / 引擎盖视角 | C |
| 车库切换车头 / 车尾 | V |
| 开关音乐 | M |
| 同一条路线重跑 | R |
| 回车库 | Esc |

## 第一趟怎么玩

- 推荐先选 **恶魔 Z**，W 按住不放。看到前车就提前移一条车道，不必为了过弯松油。第二趟再试最高 306 km/h 的黑鸟。
- 路线从临海高架进入跨海桥和港湾隧道，全程约 2.26 km。车辆会真实前进并跟车，不是贴图；碰车辆或护栏会减速。完整超车后才算成绩，没接触而且足够靠近时会加 1 次「贴身」。
- 同一辆车按 R 会重置到同一套车流。成绩页显示用时、这次运行里的同车最佳、干净超车、贴身和碰撞。没有联网和跨会话排行。
- 第一次父子对比：同一台车各跑两趟。先比谁能零碰撞，再比零碰撞时谁更快。让试车手只选一个最想改的点：转向反应、车流密度，还是隧道里的速度感。

## 音乐与修改

**《Redline Tide》** 是为本版写的 154 BPM 原创电子循环。游戏文件没有包含《湾岸 Midnight》原声、地图、Logo 或台词。引擎声在运行时生成，M 只静音音乐。

- `track.gd`：路线、护栏、灯、隧道和夜景。
- `traffic.gd`：车流出场、跟车、超车判定、碰撞。
- `game.gd`：全油门转向手感、镜头、计时、成绩。
- `music/redline-tide.ogg`：音乐；`tools/render_score.py`：配乐源程序（选改，需要 Python + NumPy；生成 WAV 后可用 ffmpeg 转 Ogg）。
- 车辆资产的归属请见 [车辆模型授权](assets/ATTRIBUTION.md)。
- 这是沿路线的街机驾驶模型，不是模拟真实高速公路的物理或规则。

首次运行无界面测试前，先运行 `godot --headless --path . --import` 导入模型，再运行 `godot --headless --path . --script res://tests/smoke.gd`。测试覆盖三车切换、滚动与转向、刹车灯、碰撞和完整通关。

### 用 Blender 修改车辆

在 `tools/garage/` 中打开对应的 `.blend` 文件即可编辑车身组件。编辑后用 Blender 后台导出，Godot 会自动重新导入更新的 GLB。以下示例使用恶魔 Z，另两款文件名为 `blackbird` 和 `reina-r32`。

```sh
blender -b tools/garage/devil-z.blend -P tools/garage/export.py -- assets/garage/devil-z.glb
```

车头在 Blender 中朝 +Y。四个车轮空物体控制轮轴，车身刹车灯使用 `BrakeLens` 材质。要从参数化源文件重新生成整套车库，可在仓库根目录运行 `blender -b -P tools/garage/build.py`。此命令会重新写入三份 Blender 文件和 GLB。
