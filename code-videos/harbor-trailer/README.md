# 潮风湾岸 · 出隧道

[官网兼容版](../../docs/media/harbor-chase-1080p.mp4) · [小体积 1080p 版](../../docs/media/harbor-chase-compact.mp4) · [分镜](brief.md) · [素材来源](sources.md) · [检查报告](review.md)

工程以 30 fps 剪辑，24 秒共 720 帧。镜头和片名字卡由 [Remotion 时间轴](project/src/Film.tsx) 控制。游戏音效与配乐由 [FFmpeg 混音脚本](mix.sh) 合成。摄影使用本仓库的 Godot 4.7.2 macOS Metal 项目。

## 重新制作

在本目录运行。需要已导入游戏资源的 Godot、Python 3、FFmpeg、Node.js 22 或更高版本。摄影片段和混音放在 `project/public/takes`，本地已有这些文件时，可直接从 `cd project` 开始改剪辑。

```sh
python3 capture.py tunnel bend bridge cockpit exit night
./mix.sh --full
cd project
npm ci
npm run check
npm run draft -- out/draft.mp4
npm run render -- ../final.mp4
cd ..
./web-encodes.sh
```

当前 Mac 使用已安装的 Chrome 渲染，可在两条渲染命令末尾加 `--browser-executable="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --concurrency=4`。在工程目录运行 `npm run studio` 即可查看并调整时间轴。保留了名为 `Opening` 的四秒小样时间轴。

## 官网播放与域名

[官网宣传片](https://g.nobodyiam.com/trailer.html?lang=zh) 从 `media.nobodyiam.com` 播放。更新影片时，将 `docs/media/` 下的三个 `harbor-chase-*.mp4` 以原文件名上传到 R2 桶 `shiokaze-bayside-trailers` 的根目录。边缘缓存有效期为一小时。

Cloudflare Pages 项目名为 `shiokaze-bayside-media`。生产环境的 R2 绑定名为 `TRAILERS`，[播放服务](media-worker.js) 通过它读取视频。项目的自定义域名是 `media.nobodyiam.com`。在 DNSPod 的 `nobodyiam.com` 下，主机记录 `media` 的类型为 `CNAME`，值为 `shiokaze-bayside-media.pages.dev`，使用默认线路。
