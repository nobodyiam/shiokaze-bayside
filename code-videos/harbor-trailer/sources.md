# 素材来源

- 六个镜头来自本仓库的 Godot 港区赛道、车辆、驾驶物理、天气、座舱和灯光。使用 [摄影脚本](capture.gd) 安排起始位置、车辆间距与机位。旧片 `docs/media/harbor-run.mp4` 仅用于参考后半段的驾驶视角和氛围。
- 车声、路面声和驾驶舱声场随实机画面录制。音乐采用本仓库收录的 MintoDog《Pure Raceway》160 BPM 版，从录音第 17.4 秒切入。作品采用 CC0，原作地址和游戏音效归属见[项目素材清单](../../assets/ATTRIBUTION.md)。
- 片名画使用游戏的中英文名。中文由 macOS 的苹方黑体排印，英文使用游戏官网的 Barlow Condensed ExtraBold Italic。工程保存透明底[片名图](project/public/title.png)，可在其他机器还原字形。Barlow 的授权见[官网字体授权](../../docs/fonts/OFL.txt)。

## 中英文说明版

用上述 24 秒母版和原音轨。新增文字的配色取自片名图。中文在 macOS 上用苹方简体半粗体排印，英文复用[官网的 Barlow Condensed ExtraBold Italic](../../docs/fonts/barlow-condensed-800-italic.woff2)。两版文案都依据以下游戏机制。

- **轮迹与刹车**　[湿路计算](../../port_weather.gd) 按四轮与新轮迹的重合程度减少轮下水量。[同速制动对照](../../tests/wet_line.gd) 比较了跟着前车轮迹和偏开 0.58 米时的制动距离。
- **水雾与视野**　[车轮水雾](../../spray_wake.gd) 分开计算两侧风挡接到的水量。[跟车测试](../../tests/spray_wake.gd) 检查了偏向一侧时的差别。侧风也会移动水雾。
- **出洞左弯**　[湿路测试](../../tests/wet_line.gd) 比较了右前轮高速压过积水和避开积水时的受力与偏转，详见[港湾追逐赛](../../README.md#港湾追逐赛)。
