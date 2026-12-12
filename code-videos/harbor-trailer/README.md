# 潮风湾岸 · 出隧道

[中文预告](https://race.nobodyiam.com/trailer?lang=zh) · [English trailer](https://race.nobodyiam.com/trailer?lang=en) · [无说明原版](../../docs/media/harbor-chase-1080p.mp4) · [分镜](brief.md) · [素材来源](sources.md) · [检查报告](review.md) · [平台投稿](publication.md)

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

## 中英文说明版

在 [DrivingNotes.tsx](project/src/DrivingNotes.tsx) 中修改三组文字。两种语言共用起止帧和动效，母版 `final.mp4` 保留原声和双语片名。缺少母版时，脚本会读取仓库里的 [1080p 原版](../../docs/media/harbor-chase-1080p.mp4)，画质受该文件的压缩影响。

```sh
(cd project && npm ci && npm run check)
./render-notes.sh --browser-executable="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
./web-encodes.sh zh
./web-encodes.sh en
```

使用 Remotion 自带浏览器时省略 `--browser-executable`。中文用苹方，其他系统需安装简体中文字体。英文复用官网字体。只做一种语言可在渲染命令的选项前加 `zh` 或 `en`。投稿用的两个文件为 `previews/harbor-chase-zh.mp4` 和 `previews/harbor-chase-en.mp4`，都直接复制源音轨。

## 官网播放与域名

官网从 `media.nobodyiam.com` 播放。将 `previews/web/` 的六个文件按原名上传到 R2 桶 `shiokaze-bayside-trailers` 根目录。每种语言有 1080p AV1（compact）、1080p H.264（1080p）和 540p H.264（lite）。不带语言后缀的原版保留供旧链接使用。边缘缓存有效期为一小时。

更改文件名时，先把 [media-worker.js](media-worker.js) 以 `_worker.js` 文件名部署到媒体项目，检查新旧地址的分段请求，再发布主站。主站由 Cloudflare Pages 的 `shiokaze-bayside` 项目跟随 GitHub 的 `main` 分支部署。

Cloudflare Pages 项目名为 `shiokaze-bayside-media`。生产环境的 R2 绑定名为 `TRAILERS`，[播放服务](media-worker.js) 通过它读取视频。项目的自定义域名是 `media.nobodyiam.com`。在 DNSPod 的 `nobodyiam.com` 下，主机记录 `media` 的类型为 `CNAME`，值为 `shiokaze-bayside-media.pages.dev`，使用默认线路。
