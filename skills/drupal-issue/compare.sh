#!/usr/bin/env bash
# Puts a before and an after screenshot side by side, with a label over each,
# for an issue comment. Uses ffmpeg (in the web container of these setups).
#
# Usage: compare.sh BEFORE.png AFTER.png OUT.png [--crop X0,Y0,X1,Y1]
#                   [--before-label TEXT] [--after-label TEXT]
#
# --crop cuts the same box out of both images first (for example just the form
# column), so the comparison stays readable once it is uploaded to GitLab.
#
# Part of https://github.com/ivanboring/marcus-drupal-dev-setup
set -euo pipefail

usage() { sed -n '5,9p' "$0" >&2; exit 2; }
[[ $# -ge 3 ]] || usage
before="$1" after="$2" out="$3"; shift 3
crop="" lb="Before" la="After"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --crop) crop="$2"; shift 2 ;;
    --before-label) lb="$2"; shift 2 ;;
    --after-label) la="$2"; shift 2 ;;
    *) usage ;;
  esac
done
[[ -f "$before" && -f "$after" ]] || { echo "compare.sh: missing input image" >&2; exit 1; }
command -v ffmpeg >/dev/null || { echo "compare.sh: needs ffmpeg" >&2; exit 1; }

font=/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf
[[ -f "$font" ]] || font="$(fc-match -f '%{file}' 'sans:bold' 2>/dev/null || true)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
printf '%s' "$lb" > "$work/before.txt"
printf '%s' "$la" > "$work/after.txt"

cut=""
if [[ -n "$crop" ]]; then
  IFS=',' read -r x0 y0 x1 y1 <<< "$crop"
  cut="crop=$((x1 - x0)):$((y1 - y0)):${x0}:${y0},"
fi
# Each side: crop, a 34 px label bar on top, a 16 px gap on the right of the
# first; then both scaled to the same height and joined.
label() {  # label <input> <textfile> <colour> <out label>
  printf '[%s]%spad=iw:ih+34:0:34:white,drawbox=x=0:y=0:w=iw:h=34:color=%s:t=fill,drawtext=fontfile=%s:textfile=%s:fontcolor=white:fontsize=20:x=10:y=7[%s]' \
    "$1" "$cut" "$3" "$font" "$2" "$4"
}
filter="$(label 0:v "$work/before.txt" 0xb91c1c b);$(label 1:v "$work/after.txt" 0x15803d a)"
filter+=";[b]pad=iw+16:ih:0:0:white[b2];[b2][a]scale2ref=oh*mdar:ih[b3][a2];[b3][a2]hstack=inputs=2[v]"
ffmpeg -y -v error -i "$before" -i "$after" -filter_complex "$filter" -map '[v]' -frames:v 1 "$out"
echo "$out"
