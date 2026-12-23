#!/usr/bin/env bash
# build/make-samples.sh <output directory>
#
# Makes what the launch check reads.
#
# Recordings: six seconds each, a steady tone for sound and three scenes
# of two seconds — red, blue, a test card — for pictures, one file for
# each container and codec the programs are released to read and
# something free encodes. samples.txt beside them says what each holds —
# the file, the codec of its sound and the codec of its picture as
# ffprobe names them, "-" for none.
#
# Still pictures: a test card as a photograph in HEIC — whole, and cut
# into tiles the way a telephone stores it, the grid of tiles wider and
# taller than the photograph — and as JPEG 2000, encoded without loss: a
# JP2 file, and a bare codestream that carries transparency. pictures.txt
# says what each holds — the file, its codec as ffprobe names it, the
# format the program is told to read it as ("-" when it finds out
# itself), the width and the height, and for a picture encoded without
# loss what cksum says of that picture as PAM ("-" otherwise).
#
# build/launch-check.sh goes by the two lists.
#
# Everything is made by the FFmpeg of the machine this runs on, with the
# AMR encoders the distribution keeps in libavcodec-extra, and the HEIC
# by heif-enc of libheif (the workflow installs the distribution's) —
# never by the programs under test: those hold no encoder but the ones
# they write their own output with.
#
# What the programs read and no free encoder writes — WMA Pro, VC-1 — has
# no sample here; the release notes name what was launched.

set -euo pipefail

mkdir -p "$1"
OUT="$(cd "$1" && pwd)"

ENCODERS="$(ffmpeg -hide_banner -encoders)"
has() {
  # Counted, not grep -q: see build/check-binary.sh.
  [ "$(echo "${ENCODERS}" | grep -c " $1 ")" != "0" ]
}
for ENCODER in libmp3lame aac libvorbis libopus flac wmav2 mp2 pcm_s16le pcm_s16be pcm_mulaw \
  libopencore_amrnb libvo_amrwbenc \
  libx264 libx265 libvpx libvpx-vp9 mpeg4 h263 mpeg2video wmv2 mjpeg prores_ks libtheora \
  libopenjpeg pam png; do
  has "${ENCODER}" || { echo "ERROR: the FFmpeg of this machine has no ${ENCODER} encoder" >&2; exit 1; }
done
command -v heif-enc > /dev/null \
  || { echo "ERROR: heif-enc of libheif is not on this machine" >&2; exit 1; }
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
# AMR as telephones record it: narrow-band at 8 kHz, wide-band at 16 kHz.
sound tone.amr amr_nb -c:a libopencore_amrnb -ar 8000
sound tone.awb amr_wb -c:a libvo_amrwbenc -ar 16000 -f amr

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
# 3GP as older telephones record it. H.263 has its own picture sizes.
scenes scenes-h263.3gp amr_nb h263 -c:v h263 -s 352x288 -c:a libopencore_amrnb -ar 8000

# What the pictures are made from; not a sample itself.
SOURCES="$(mktemp -d)"
trap 'rm -rf "${SOURCES}"' EXIT

: > "${OUT}/pictures.txt"

# photograph <file> <arguments of heif-enc…> — the test card, 1000x700, in HEIC
ffmpeg -nostdin -v error -y -f lavfi -i "testsrc=s=1000x700" -frames:v 1 "${SOURCES}/photograph.png"
photograph() {
  local file="$1"
  shift
  heif-enc "$@" -o "${OUT}/${file}" "${SOURCES}/photograph.png" > /dev/null
  echo "${file} hevc - 1000 700 -" >> "${OUT}/pictures.txt"
}

photograph photo.heic
# Tiles of 256: a grid of 1024x768 around a photograph of 1000x700.
photograph photo-tiles.heic --cut-tiles 256
# The number of tiles, the size of the grid and the size of the photograph.
GRID="$(ffprobe -v error -show_entries stream_group_component=nb_tiles,coded_width,coded_height,width,height \
  -of default=noprint_wrappers=1:nokey=1 "${OUT}/photo-tiles.heic" | tr '\n' ' ')"
[ "${GRID}" = "12 1024 768 1000 700 " ] \
  || { echo "ERROR: photo-tiles.heic holds '${GRID}', not 12 tiles in a grid of 1024x768 around 1000x700" >&2; exit 1; }

# lossless <file> <format of JPEG 2000> <pixel format> <source of the picture>
# The picture is kept as PAM first — the very samples that go into the
# encoder — and what cksum says of that file goes into pictures.txt.
lossless() {
  local file="$1" format="$2" pixels="$3" source="$4" exact="${SOURCES}/$1.pam"
  ffmpeg -nostdin -v error -y -f lavfi -i "${source}" -frames:v 1 -pix_fmt "${pixels}" -c:v pam -f image2 "${exact}"
  ffmpeg -nostdin -v error -y -i "${exact}" -frames:v 1 -c:v libopenjpeg -format "${format}" -f image2 "${OUT}/${file}"
  echo "${file} jpeg2000 j2k_pipe 320 240 $(cksum < "${exact}")" >> "${OUT}/pictures.txt"
}

lossless page.jp2 jp2 rgb24 "testsrc=s=320x240"
# Transparent on the left, solid on the right.
lossless page-alpha.j2k j2k rgba "testsrc=s=320x240,format=rgba,geq=r='r(X,Y)':g='g(X,Y)':b='b(X,Y)':a='255*X/W'"

# What the programs must refuse: a playlist. It names the transport
# stream beside it, which a full FFmpeg goes on to open and read as the
# recording — so a program that reads this one does read playlists.
printf '#EXTM3U\n#EXT-X-TARGETDURATION:10\n#EXTINF:6.0,\nscenes-h264.ts\n#EXT-X-ENDLIST\n' \
  > "${OUT}/playlist.m3u8"
ffprobe -v error "${OUT}/playlist.m3u8" > /dev/null \
  || { echo "ERROR: the FFmpeg of this machine does not read playlist.m3u8: it shows nothing" >&2; exit 1; }

cat "${OUT}/samples.txt" "${OUT}/pictures.txt"
ls -l "${OUT}"
