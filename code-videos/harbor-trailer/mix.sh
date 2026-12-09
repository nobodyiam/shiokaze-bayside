#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
takes=project/public/takes
# Continue the first engine under the cut. The score arrives after the
# approaching car is audible and opens up as the tunnel gives way to daylight.
ffmpeg -v error -nostdin -y -i "$takes/tunnel.mp4" -i "$takes/bend.mp4" -ss 17.4 -i ../../music/pure-raceway.ogg \
  -filter_complex "[0:a]atrim=start=0.133333:end=2.133333,asetpts=PTS-STARTPTS,afade=in:d=0.018,afade=out:st=1.69:d=0.31[a]; \
[1:a]atrim=start=0:end=2.366667,asetpts=PTS-STARTPTS,afade=in:d=0.24,adelay=1633:all=1[b]; \
[2:a]aresample=48000,atrim=duration=4,asetpts=PTS-STARTPTS,volume=-12.5dB,afade=in:st=0.3:d=1.22[m]; \
[a][b][m]amix=inputs=3:normalize=0,alimiter=limit=0.89:level=0:latency=1,atrim=duration=4,afade=out:st=3.96:d=0.04[mix]" \
  -map '[mix]' -ar 48000 -c:a pcm_s24le "$takes/opening-mix.wav"

# The four-second sample and the finished cut share the same initial mix.
# Start the incoming perspectives just before each cut, then let the score
# resolve before the last engine note. The cabin take carries the game's
# actual closed-window exhaust and rain mix.
if [[ ${1:-} == "--full" ]]; then
  ffmpeg -v error -nostdin -y -i "$takes/tunnel.mp4" -i "$takes/bend.mp4" \
    -i "$takes/bridge.mp4" -i "$takes/cockpit.mp4" -i "$takes/exit.mp4" -i "$takes/night.mp4" \
    -ss 17.4 -i ../../music/pure-raceway.ogg \
    -filter_complex "[0:a]atrim=start=0.133333:end=2.133333,asetpts=PTS-STARTPTS,afade=in:d=0.018,afade=out:st=1.69:d=0.31[a]; \
[1:a]atrim=duration=2.51,asetpts=PTS-STARTPTS,afade=in:d=0.24,afade=out:st=2.33:d=0.18,adelay=1633:all=1[b]; \
[2:a]atrim=duration=5.34,asetpts=PTS-STARTPTS,afade=in:d=0.22,afade=out:st=5.08:d=0.26,adelay=3867:all=1[c]; \
[3:a]atrim=duration=7.32,asetpts=PTS-STARTPTS,afade=in:d=0.23,afade=out:st=7.04:d=0.28,adelay=8867:all=1[d]; \
[4:a]atrim=duration=6.34,asetpts=PTS-STARTPTS,afade=in:d=0.25,afade=out:st=6.07:d=0.27,adelay=15867:all=1[e]; \
[5:a]atrim=duration=2.133,asetpts=PTS-STARTPTS,afade=in:d=0.24,afade=out:st=1.58:d=0.55,adelay=21867:all=1[f]; \
[6:a]aresample=48000,atrim=duration=24,asetpts=PTS-STARTPTS,volume=-12.5dB,afade=in:st=0.3:d=1.22,afade=out:st=22.66:d=0.94[m]; \
[a][b][c][d][e][f][m]amix=inputs=7:normalize=0,alimiter=limit=0.89:level=0:latency=1,atrim=duration=24[mix]" \
    -map '[mix]' -ar 48000 -c:a pcm_s24le "$takes/trailer-mix.wav"
fi
