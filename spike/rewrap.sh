#!/bin/bash
# THROWAWAY (C-860, step 1). Rewraps one video for Apple's player without re-encoding the picture.
#   ./rewrap.sh FILE [copy|flac|eac3]     audio: kept as it is, lossless, or Dolby Digital Plus (default flac)
# Writes out/<name>/index.m3u8 and out/<name>/facts.json (ffprobe's reading of the file), then lists it in out/list.json.
set -euo pipefail
in="$1"; audio="${2:-flac}"; here="$(cd "$(dirname "$0")" && pwd)"
name="$(printf "%s" "$(basename "${in%.*}")" | tr -c 'A-Za-z0-9._-' '_')-$audio"; out="$here/out/$name"; mkdir -p "$out"
ffprobe -v error -print_format json -show_format -show_streams "$in" > "$out/facts.json"
case "$audio" in copy) a=(-c:a copy);; flac) a=(-c:a flac -strict -2);; eac3) a=(-c:a eac3 -b:a 768k);; *) echo "audio: copy, flac or eac3" >&2; exit 2;; esac
codec="$(ffprobe -v error -select_streams v:0 -show_entries stream=codec_name -of csv=p=0 "$in")"
tag=(); [[ "$codec" == hevc ]] && tag=(-tag:v hvc1)
ffmpeg -hide_banner -loglevel warning -y -i "$in" -map 0:v:0 -map 0:a:0 -c:v copy "${tag[@]}" "${a[@]}" -sn \
  -f hls -hls_time 6 -hls_playlist_type vod -hls_segment_type fmp4 -hls_flags independent_segments \
  -hls_segment_filename "$out/seg%05d.m4s" "$out/index.m3u8"
python3 - "$here/out" <<'PY'
import json, os, sys
root = sys.argv[1]
json.dump(sorted(d for d in os.listdir(root) if os.path.exists(f"{root}/{d}/index.m3u8")), open(f"{root}/list.json", "w"))
PY
echo "ready: $name"
