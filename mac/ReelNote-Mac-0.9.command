#!/bin/bash
# ReelNote Mac 0.9
set -euo pipefail
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
fail(){ printf '%s\n' "$*" >&2; exit 1; }
compress(){
 local start=$1 end=$2 mid out
 printf -v out '%s/ReelNote-%04d.mp4' "$dest" "$count"
 echo "Encoding part $count"
 ffmpeg -nostdin -v error -y -ss "$(awk -v x="$start" 'BEGIN{print x/1000}')" -i "$src" -t "$(awk -v x="$((end-start))" 'BEGIN{print x/1000}')" -map 0:v:0 -map '0:a:0?' -vf "scale='min(1920,iw)':'min(1920,ih)':force_original_aspect_ratio=decrease:force_divisible_by=2" -c:v libx264 -threads 3 -preset veryfast -crf 22 -pix_fmt yuv420p -c:a aac -b:a 96k -movflags +faststart "$tmp/work.mp4"
 if [ "$(wc -c <"$tmp/work.mp4")" -le "$cap" ]; then
 mv "$tmp/work.mp4" "$out"; count=$((count+1))
 else
 ((end-start>=1000)) || fail 'Choose a larger limit'
 mid=$(((start+end)/2)); compress "$start" "$mid"; compress "$mid" "$end"
 fi
}
process(){
 local duration step pos end
 duration=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$src" | awk '{printf "%.0f",$1*1000}')
 ((duration>0)) || fail 'No video duration'
 count=1; pos=0; step=$((cap/400))
 while ((pos<duration)); do
 end=$((pos+step)); if ((duration-end<500)); then end=$duration; fi
 compress "$pos" "$end"; pos=$end
 done
}
if [[ "${BASH_SOURCE[0]}" != "$0" ]]; then return; fi
mode=$(osascript -e 'button returned of (display dialog "ReelNote 0.9   •   Compress & share" buttons {"Update","YouTube","Video file"} default button 3)')
if [[ "$mode" == Update ]]; then
 next=$(osascript -e 'POSIX path of (choose file with prompt "Choose a trusted newer ReelNote Mac .command file")')
 [[ "$next" == *.command ]] && grep -q '^# ReelNote Mac ' "$next" || fail 'Expected ReelNote Mac launcher'
 new=$(sed -n '2s/^# ReelNote Mac //p' "$next")
 [[ "$new" =~ ^[0-9]+\.[0-9]+$ ]] && awk -v n="$new" 'BEGIN{split(n,a,".");exit !(a[1]>0||a[2]>9)}' || fail 'Choose a newer version'
 mkdir -p "$HOME/Applications"
 target="$HOME/Applications/ReelNote-Mac-$new.command"
 [[ ! -e "$target" ]] || fail 'Already installed'
 cp -n "$next" "$target"; chmod u+x "$target"; open -R "$target"; exit
fi
command -v ffmpeg && command -v ffprobe || fail 'Install FFmpeg first with brew install ffmpeg'
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
if [[ "$mode" == YouTube ]]; then
 command -v yt-dlp || fail 'Install yt-dlp with brew install yt-dlp'
 url=$(osascript -e 'text returned of (display dialog "Paste a YouTube link you have permission to save" default answer "")')
 [[ "$url" =~ ^https://([a-zA-Z0-9-]+\.)*(youtube\.com|youtu\.be)/ ]] || fail 'Expected YouTube URL'
 src=$(yt-dlp --ignore-config --no-playlist --print after_move:filepath -S 'res:1080' -o "$tmp/source.%(ext)s" -- "$url")
else
 src=$(osascript -e 'POSIX path of (choose file with prompt "Choose a video to compress")')
fi
mb=$(osascript -e 'item 1 of (choose from list {"10","25","50","100","Custom"} with prompt "Maximum MB per clip" default items {"25"})')
if [[ "$mb" == Custom ]]; then mb=$(osascript -e 'text returned of (display dialog "Maximum MB per clip" default answer "25")'); fi
[[ "$mb" =~ ^[1-9][0-9]{0,3}$ ]] && ((mb<=2000)) || fail 'Choose 1–2000 MB'
cap=$((mb*1000000))
mkdir -p "$HOME/Movies/ReelNote"
dest=$(mktemp -d "$HOME/Movies/ReelNote/Video-XXXXXX")
process
open "$dest"
action=$(osascript -e 'button returned of (display dialog "Clips ready in Finder. Select a clip and use Share or drag it to your agent." buttons {"Transcribe","Done"} default button 2)')
if [[ "$action" == Transcribe ]]; then
 command -v whisper || fail 'Optional transcription needs OpenAI Whisper CLI'
 whisper "$src" --model base.en --output_format txt --output_dir "$dest"
fi
