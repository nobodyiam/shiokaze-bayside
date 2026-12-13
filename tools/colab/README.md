# 港区烘焙与实机验证

港区的自由驾驶、比赛和漂移练习都会[默认开启](../../port_finish.gd#L7)轻量调色、车漆环境补光和车辆局部遮蔽。正常启动游戏即可，烘焙结果随游戏加载，无需连接 Colab。漂移练习从隧道内起步，车漆的室外补光会在出洞时自动恢复。回到车库后会还原车库的光照和调色。

## 可选的画质对比试驾

F8 仅在下方的对比试驾中生效，开关状态不写入正常游戏的存档。

在已经用 Godot 4.7.2 导入过的 macOS 工程根目录运行以下任一条。试驾实例使用独立的临时存档。

~~~bash
./tools/colab/try.command
CAR=2 ./tools/colab/try.command --night
CAR=1 ./tools/colab/try.command --race --sunny
~~~

按 F8 切换主相机曲线、车漆补光和局部遮蔽，按 C 切换机位，按 Esc 离开。F8 两边都保留新版云层、灯光和路面贴图。若要看含贴图的完整变化，请对比原提交 `17f1daf`。

单项测试时，每次只改一个开关。可以对比桥面背光、白色 R32 的车门与翼子板、仪表台接缝。为估计同机位波动，本次对 10 个固定机位依次拍摄了全开、关调色、关补光、关遮蔽、全开复拍，共 50 张。复测方法见下方的单项对照命令。

### 进游戏的部分

- [主相机](../../port_finish.gd)根据黄昏、月夜、晴天分别取 82%、50%、70% 强度，在 18% 灰和灯光高光区减弱曲线。色调映射之后只查一次表，后视镜和湿路反射不重复调色。回到车库时还原环境。
- [车漆](../../shaders/paint_light.gdshaderinc)使用桥面、引桥、洞口和码头的六向辐照度。三种天气共 72 个视图。每辆赛车按自己的里程取样，进隧道收掉室外光，绕圈时平滑接回桥面。晴天的补光额外乘 0.46。
- [车辆导入器](../car_shadow_import.gd)读取五辆车的环境光遮蔽，写入车身网格的 UV2。每顶点发射 8,192 条射线，最长 22 厘米。仅内饰和固定饰件使用遮蔽，保护外漆、灯罩和活动驾驶员。原始 GLB 哈希或索引流不符时跳过旧数据并给出警告。导入前后顶点、法线、索引和 LOD 保持不变。
- 15 张同尺寸派生图包括远云、云层透射、局部雨云、两张隧道口间接光、两张水线反射和八张路面预滤图。原始 JPEG 扫描与环境全景保持原样。上一轮把路面扫描从 1024 像素缩至 256 再还原，Real-ESRGAN 的 PSNR 为 26.39 dB，双三次插值为 27.03 dB。这张图采用原始扫描，更能保留实际细节。
- 本地渲染另修复了兼容模式的风挡反射、夜间车灯实例变量耗尽和暗部路牌反光。普通车流共享近光材质，五辆赛车独立控制。Akashio MR 与 Umitsubame R 的矩形灯补齐了远处光晕。在 20 米和 55 米处分别用遮挡物检查。见[光晕和遮挡测试](../../tests/portal_light.gd)。
- `lite/` 保存最初试驾的系数作为参照。游戏只加载新的 [paint_light.gd](../../assets/harbor/paint_light.gd) 及导入后的模型和贴图。

## 实测

2026 年 12 月 12 日在 Colab NVIDIA L4 上运行 `suite.py --production`，七个脚本共约 76.67 秒。计时包含每个子进程初始化与写盘，另计排队、上传、安装和下载。

|任务|秒|参数|
|---|---:|---|
|车辆局部遮蔽|30.35|五车共 630,072 个顶点，约 51.62 亿次射线查询|
|隧道口间接光|19.17|65,536 条入射光线，6 次反弹|
|局部雨云|7.52|保留原分层和边缘采样布局|
|车漆与水线|6.99|三种天气，四个采样点，六向分解|
|远云与透射|6.14|沿光路的步长减半|
|路面与混凝土|3.90|保留路面预滤级别，混凝土只作对照|
|调色|2.59|对 8 个选定机位搜索 16,761 组候选，增益 1.28，支点 0.376|

在 M1 Pro 上用 Godot Mobile 和 Metal 以 1600 × 900 重放三段比赛，各有 4 辆对手车、44 辆交通车。每次每段预热 25 帧后测 150 帧。每帧包含两次 60 Hz 物理步进和一次图形提交，关闭垂直同步，音频使用 Dummy。每组结束位置一致。下表单位为毫秒，数值越小越快。

最终复测将原版、最终版、仅隐藏两组矩形灯光晕的最终版轮换次序，各跑 3 轮，共 4,050 帧。最后一组在基准脚本的 `--` 之后传入 `--no-rect-halos`。每个中位数和 P95 均汇总该组的 450 帧。

|起点和车型|原版中位数|最终版中位数|隐藏两组光晕的中位数|原版 P95|最终版 P95|
|---|---:|---:|---:|---:|---:|
|桥面 706 m，Z|31.35|30.04|30.90|42.92|39.06|
|隧道 1,580 m，R32|24.37|23.56|24.72|30.78|29.87|
|夜港 1,695 m，Z|28.26|27.45|28.19|35.56|33.74|

汇总时最终版快约 0.81–1.31 毫秒，但单看第一轮三个场景都慢 0.17–0.25 毫秒。桥面场景原版各轮中位数在 29.59–33.74 毫秒之间波动，超过组间差距。只隐藏两组光晕也没有稳定的耗时收益。修复车灯前的首批 2,700 帧中，三段中位数分别由 27.54、21.96、25.43 增至 27.84、22.03、25.84 毫秒。两批实测都没能证明稳定的实时提速，Colab 的加速收益体现在离线制作环节。

## 重新采集

以下示例在 macOS 工程根目录的 zsh 中运行。使用 Godot 4.7.2、Python 3.12 或 3.13、NumPy 和 Pillow。先导入项目再采集。命令在副本里取样，保存本机显示变换前的半精度画面。直方图在转换为 sRGB 之后计算。`--off` 关闭旧曲线和补光，避免把它们重复烘入下一次结果。此次测量用的是原提交的素材。将来根据更新后的素材重做时，数值可能有变化。

~~~bash
set -e
ROOT="$PWD"
GODOT=/Applications/Godot.app/Contents/MacOS/Godot
LAB=$(mktemp -d)
echo "$LAB"
mkdir -p "$LAB"/{work,inputs/{mesh,portal,raw},scans,reference,tools/{colab,harbor}}
rsync -a --exclude=.git --exclude=.godot/editor --exclude=docs --exclude=code-videos ./ "$LAB/work/"
python3 tools/colab/collect.py "$LAB/work"
cp tools/colab/{coachwork,display,grade,nearby,offshore,portal,reflect,suite,surfaces}.py "$LAB/tools/colab/"
cp tools/harbor/{clouds.cpp,cloud_light.py,portal_light.py,showers.py} "$LAB/tools/harbor/"
cp assets/harbor/{asphalt-color,asphalt-normal,asphalt-rough,portal-concrete,portal-concrete-normal}.jpg "$LAB/scans/"
cd "$LAB"
"$GODOT" --path work --headless --script res://geometry.gd -- "$LAB/inputs/mesh"
capture=( "$GODOT" --path work --audio-driver Dummy --disable-vsync --fixed-fps 60 )
"${capture[@]}" --rendering-method gl_compatibility --script res://collect.gd -- "$LAB/inputs/portal" --portal-light
"${capture[@]}" --rendering-method gl_compatibility --script res://collect.gd -- "$LAB/inputs/raw"
"${capture[@]}" --rendering-method mobile --rendering-driver metal --script res://compare.gd -- "$LAB/reference" 0 --off
python3 tools/colab/display.py reference
python3 tools/colab/grade.py reference hist-srgb.json
python3 tools/colab/suite.py --production --plan
COPYFILE_DISABLE=1 tar -czf inputs.tgz tools inputs scans hist-srgb.json
~~~

## 在 Colab 上重做

下方会分配计费的 L4。使用已登录的 `colab` 命令行，上传内容仅限前面列出的计算输入。实测运行时内置 PyTorch、CuPy、Pillow、SciPy 和 NumPy。分块是为了避免一次传输超时。实际执行前可用 `--only` 限制任务，比如 `--production --only grade probes`。仅有部分结果时安装器会拒绝整套替换。

~~~bash
(
  set -e
  cd "$LAB"
  session="bayside-$(date +%s)"
  colab new --session "$session" --gpu L4
  trap 'colab stop --session "$session"' EXIT
  transfer=$(mktemp -d)
  split -b 10m inputs.tgz "$transfer/port-part-"
  for chunk in "$transfer"/port-part-*; do
    colab upload --session "$session" "$chunk" "/content/${chunk##*/}"
  done
  shasum -a 256 inputs.tgz > inputs.sha256
  colab upload --session "$session" inputs.sha256 /content/inputs.sha256
  colab exec --session "$session" --timeout 600 <<'PY'
import hashlib, os, subprocess, sys, tarfile
from pathlib import Path
os.chdir("/content")
data = b"".join(p.read_bytes() for p in sorted(Path(".").glob("port-part-*")))
assert hashlib.sha256(data).hexdigest() == Path("inputs.sha256").read_text().split()[0]
Path("inputs.tgz").write_bytes(data)
with tarfile.open("inputs.tgz") as archive:
    archive.extractall(filter="data")
subprocess.run("uv pip install --system --no-deps warp-lang==1.20.1".split(), check=True)
subprocess.run([sys.executable, "tools/colab/suite.py", "--production"], check=True)
subprocess.run(["tar", "-czf", "baked.tgz", "results"], check=True)
Path("baked.sha256").write_text(hashlib.sha256(Path("baked.tgz").read_bytes()).hexdigest()+"  baked.tgz"+chr(10))
PY
  colab download --session "$session" /content/baked.sha256 baked.sha256
  colab download --session "$session" /content/baked.tgz baked.tgz
  shasum -a 256 -c baked.sha256
  tar -xzf baked.tgz
)
colab usage
~~~

## 安装和检查

安装器先验证数据的尺寸、色彩空间、曲线单调性和几何签名。省去 `--apply` 仅列差异。首次导入会直接读取遮蔽。旧工程缓存可能没有记录导入器外部文件的变化。已有缓存时关闭该项目的编辑器，运行重导脚本，它只临时移走五辆车对应的生成文件，并在失败时还原旧缓存。

~~~bash
cd "$ROOT"
python3 tools/colab/install.py "$LAB"
python3 tools/colab/install.py "$LAB" --apply
python3 tools/colab/reimport.py --godot "$GODOT"
for check in port_optics portal_light wet_optics sky_capture harbor_showers; do
  "$GODOT" --path . --rendering-method mobile --rendering-driver metal \
    --audio-driver Dummy --script "res://tests/$check.gd"
done
"$GODOT" --path . --rendering-method mobile --rendering-driver metal \
  --audio-driver Dummy --disable-vsync --fixed-fps 30 --script "$ROOT/tools/colab/traffic_bench.gd"
~~~

下面的录屏脚本导出 480 张固定路径画面，需要约 5.2 GiB 临时空间和 FFmpeg。它控制机位与天气，不用于测比赛速度。单张截图可把 `--drive` 改成 `--only race,tunnel,night`，随后通过 `display.py` 编码为 PNG。

~~~bash
mkdir -p "$LAB/clip"
"$GODOT" --path . --audio-driver Dummy --disable-vsync --fixed-fps 60 \
  --rendering-method mobile --rendering-driver metal --script "$ROOT/tools/colab/compare.gd" \
  -- "$LAB/clip" 0 --drive
python3 tools/colab/movie.py "$LAB/clip" "$LAB/driving.mp4"
~~~

采集单项对照时，在静帧命令中启用 `--detail` 可选择 `dash` 仪表台近景。以下例子拍摄 R32 的两处细节。复拍 Z 的桥上追车时，将车型改为 0 并选 `--only race`。

~~~bash
for key in all grade fill ao repeat; do
  flags=()
  if [[ "$key" != all && "$key" != repeat ]]; then flags=( "--without-$key" ); fi
  mkdir -p "$LAB/detail/$key"
  "$GODOT" --path . --audio-driver Dummy --disable-vsync --fixed-fps 60 \
    --rendering-method mobile --rendering-driver metal --script "$ROOT/tools/colab/compare.gd" \
    -- "$LAB/detail/$key" 2 --detail --only rear,dash "${flags[@]}"
done
python3 tools/colab/display.py "$LAB"/detail/*
~~~
