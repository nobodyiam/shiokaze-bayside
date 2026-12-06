# 潮风湾岸 / SHIOKAZE BAYSIDE RUN · v0.4

一段虚构的港湾夜间高速，不是原作移植。目标：可以全程踩着油门，靠变道超车，在撞上之前用手感把那几厘米留出来。

## v0.4 车辆更新

鹭影 GT 改用 Blender 重建的原创 Aonagi 车身：以九十年代末双门 GT 的比例为参考，独立网格轮毂、刹车、灯组、轮拱和尾翼。车库按 **V** 看前后，驾驶时按 **C** 切视角。引擎参数、转向、碰撞、车流、赛道和配乐未改；赤刃 R 和岩雀 RS 保留原外观。

## 在 Mac 上玩

1. 解压，打开 [Godot 4 macOS 标准版](https://godotengine.org/download/osx/)（不需要 .NET；测试版本 Godot 4.7.2）。
2. 在项目管理器选择 **Import / 导入**，打开解压目录里的 `Shiokaze-Bayside/project.godot`。
3. 在编辑器右上角点 **▶ 运行项目**（F5），选车后按 Enter。这个包是可编辑工程，不是已签名的独立 Mac 应用。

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

- 推荐先选 **鹭影 GT**，W 按住不放。看到前车就提前移一条车道，不必为了过弯松油。第二趟再试最高 306 km/h 的赤刃 R。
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

无界面测试：`godot --headless --path . --script res://tests/smoke.gd`。测试包含键盘、音乐、正面碰撞、贴身判定和一个转向脚本的全油门完整通关。

### 用 Blender 修改鹭影 GT

随附的 `Aonagi-GT.blend` 将车身组件、轮组和灯光保留为可编辑物件。游戏读取 `assets/aonagi-gt.glb`。提供 `tools/build_car.py`（生成车和棚拍场景）及 `tools/pack_runtime.py`（按材质与轮组合并，去掉棚拍灯光和地面）。改完可在 Blender 4.3+ 运行：`blender -b Aonagi-GT.blend -P tools/pack_runtime.py -- assets/aonagi-gt.glb`。保留 WheelFrontL/R 与 WheelRearL/R 节点名；车辆在 Blender 中朝 +Y，进入 Godot 后朝 -Z。
