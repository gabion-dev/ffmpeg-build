#!/usr/bin/env bash
# build/make-samples.sh <output directory>
#
# Makes the recordings the launch check reads: six seconds each, a steady
# tone for sound and three scenes of two seconds — red, blue, a test
# card — for pictures, one file for each container and codec the
# programs are released to read and something free encodes. They are
# made by the FFmpeg of the machine this runs on (the workflow installs
# the distribution's), never by the programs under test: those hold no
# encoder but the two they write their own output with.
#
# samples.txt beside them says what each holds — the file, the codec of
# its sound and the codec of its picture as ffprobe names them, "-" for
# none — and is what build/launch-check.sh goes by.
#
# What the programs read and no free encoder writes — AMR, WMA Pro, VC-1 —
# has no sample here; the release notes name what was launched.

set -euo pipefail

mkdir -p "$1"
OUT="$(cd "$1" && pwd)"

ENCODERS="$(ffmpeg -hide_banner -encoders)"
has() {
  # Counted, not grep -q: see build/check-binary.sh.
  [ "$(echo "${ENCODERS}" | grep -c " $1 ")" != "0" ]
}
for ENCODER in libmp3lame aac libvorbis libopus flac wmav2 mp2 pcm_s16le pcm_s16be pcm_mulaw \
  libx264 libx265 libvpx libvpx-vp9 mpeg4 mpeg2video wmv2 mjpeg prores_ks libtheora; do
  has "${ENCODER}" || { echo "ERROR: the FFmpeg of this machine has no ${ENCODER} encoder" >&2; exit 1; }
done
if has libsvtav1; then
  AV1="libsvtav1"
elif has libaom-av1; then
  AV1="libaom-av1 -cpu-used 8"
else
  echo "ERROR: the FFmpeg of this machine has no AV1 encoder" >&2
  exit 1
fi

: > "${OUT}/samples.txt"

# sound <file> <codec ffprobe names> <encoder arguments…>
sound() {
  local file="$1" codec="$2"
  shift 2
  ffmpeg -nostdin -v error -y -f lavfi -i "sine=frequency=440:duration=6" "$@" "${OUT}/${file}"
  echo "${file} ${codec} -" >> "${OUT}/samples.txt"
}

# scenes <file> <sound codec> <picture codec> <encoder arguments…>
scenes() {
  local file="$1" sound="$2" picture="$3"
  shift 3
  ffmpeg -nostdin -v error -y \
    -f lavfi -i "color=c=red:s=320x240:d=2:r=25" \
    -f lavfi -i "color=c=blue:s=320x240:d=2:r=25" \
    -f lavfi -i "testsrc=s=320x240:d=2:r=25" \
    -f lavfi -i "sine=frequency=440:duration=6" \
    -filter_complex "[0:v][1:v][2:v]concat=n=3:v=1:a=0,format=yuv420p[v]" \
    -map "[v]" -map 3:a "$@" "${OUT}/${file}"
  echo "${file} ${sound} ${picture}" >> "${OUT}/samples.txt"
}

sound tone.mp3 mp3 -c:a libmp3lame
sound tone.m4a aac -c:a aac
sound tone.aac aac -c:a aac -f adts
sound tone.ogg vorbis -c:a libvorbis
sound tone.opus opus -c:a libopus
sound tone.flac flac -c:a flac
sound tone.wav pcm_s16le -c:a pcm_s16le
sound phone.wav pcm_mulaw -c:a pcm_mulaw -ar 8000
sound tone.aiff pcm_s16be -c:a pcm_s16be
sound tone.wma wmav2 -c:a wmav2

scenes scenes-h264.mp4 aac h264 -c:v libx264 -c:a aac
scenes scenes-hevc.mp4 aac hevc -c:v libx265 -tag:v hvc1 -c:a aac
scenes scenes-h264.ts aac h264 -c:v libx264 -c:a aac -f mpegts
scenes scenes-vp9.webm opus vp9 -c:v libvpx-vp9 -c:a libopus
scenes scenes-vp8.webm vorbis vp8 -c:v libvpx -c:a libvorbis
# shellcheck disable=SC2086
scenes scenes-av1.mkv opus av1 -c:v ${AV1} -c:a libopus
scenes scenes-mpeg4.avi mp3 mpeg4 -c:v mpeg4 -c:a libmp3lame
scenes scenes-mpeg2.mpg mp2 mpeg2video -c:v mpeg2video -c:a mp2
scenes scenes-wmv.wmv wmav2 wmv2 -c:v wmv2 -c:a wmav2
scenes scenes-mjpeg.mov pcm_s16le mjpeg -c:v mjpeg -c:a pcm_s16le
scenes scenes-prores.mov pcm_s16le prores -c:v prores_ks -pix_fmt yuv422p10le -c:a pcm_s16le
scenes scenes-theora.ogv vorbis theora -c:v libtheora -c:a libvorbis

# What the programs must refuse: a playlist that points elsewhere. Read
# as a recording, it would have a full FFmpeg open whatever it names.
printf '#EXTM3U\n#EXT-X-TARGETDURATION:10\n#EXTINF:10.0,\nfile:///etc/hostname\n#EXT-X-ENDLIST\n' \
  > "${OUT}/playlist.m3u8"

cat "${OUT}/samples.txt"
ls -l "${OUT}"
