#!/usr/bin/env bash
# Build web audio from generated sources: loudness-normalised, trimmed MP3s in public/assets/audio.
# Usage: bash scripts/assets/build_audio.sh
set -euo pipefail
cd "$(dirname "$0")/../.."
SRC=assets/audio_src
OUT=public/assets/audio
mkdir -p "$OUT/sfx" "$OUT/music"

for f in "$SRC"/bgm_*.mp3; do
  n=$(basename "$f" .mp3); n=${n#bgm_}
  ffmpeg -y -loglevel error -i "$f" -af "loudnorm=I=-17:TP=-1.5:LRA=11" -ar 44100 -ac 2 -b:a 112k "$OUT/music/$n.mp3"
done

LOOPS="amb_wind amb_water heartbeat"
for f in "$SRC"/sfx/*.mp3; do
  n=$(basename "$f" .mp3)
  if [[ " $LOOPS " == *" $n "* ]]; then
    ffmpeg -y -loglevel error -i "$f" -af "loudnorm=I=-20:TP=-2" -ar 44100 -ac 1 -b:a 80k "$OUT/sfx/$n.mp3"
  else
    ffmpeg -y -loglevel error -i "$f" -af "silenceremove=start_periods=1:start_threshold=-45dB,loudnorm=I=-14:TP=-1:LRA=7,afade=t=out:st=0:d=0.001" -ar 44100 -ac 1 -b:a 96k "$OUT/sfx/$n.mp3"
  fi
done

# Catalog metal impacts (sfxmint) as extra variants for glancing blows.
i=1
for n in 02 05; do
  ffmpeg -y -loglevel error -i "assets/catalog/sfxmint-impact-sword/impact-sword-$n.wav" -af "silenceremove=start_periods=1:start_threshold=-45dB,loudnorm=I=-15:TP=-1" -ar 44100 -ac 1 -b:a 96k "$OUT/sfx/metal$i.mp3"
  i=$((i+1))
done
du -sh "$OUT/music" "$OUT/sfx"
ls -la "$OUT/music"
