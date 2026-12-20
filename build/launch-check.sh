#!/bin/sh
# build/launch-check.sh <directory with ffmpeg and ffprobe> <version> <samples>
#
# The launch check of the released programs, on a machine of their own
# system and architecture: they must say the version of the release and
# do what Gabion's file parser has them do with every recording of
# build/make-samples.sh —
#
#   ffprobe  names the sound and the picture of the file;
#   ffmpeg   writes the sound out as 16-bit mono samples at 16 kHz, and
#            the picture as JPEG frames taken where the scene changes;
#
# and they must refuse what they are built not to read: a playlist, and
# an address on the network.
#
# POSIX sh and nothing beyond what a bare container has, so it runs in
# one with nothing installed. The directory with the programs and the
# samples may be read-only: everything is written to a directory of its
# own.

set -eu

PROGRAMS="$1"
VERSION="$2"
SAMPLES="$3"

FFMPEG="${PROGRAMS}/ffmpeg"
FFPROBE="${PROGRAMS}/ffprobe"

fail() {
  echo "ERROR: $*" >&2
  exit 1
}

for PROGRAM in "${FFMPEG}" "${FFPROBE}"; do
  SAID="$("${PROGRAM}" -hide_banner -version | head -n 1)"
  case "${SAID}" in
    *" version ${VERSION} "*) echo "${SAID}" ;;
    *) fail "'${SAID}' is not version ${VERSION}" ;;
  esac
done

WORK="$(mktemp -d)"

# Six seconds of 16-bit mono at 16 kHz, give or take what an encoder pads.
LEAST=172800
MOST=211200

# codec <file> <a|v> — the codec of the first stream of that kind, as ffprobe names it.
# The first line of the answer: a transport stream names its streams twice,
# once under its programme.
codec() {
  "${FFPROBE}" -v error -select_streams "$2:0" -show_entries stream=codec_name \
    -of default=noprint_wrappers=1:nokey=1 "$1" | head -n 1
}

COUNT=0
while read -r FILE SOUND PICTURE; do
  RECORDING="${SAMPLES}/${FILE}"
  [ -f "${RECORDING}" ] || fail "${FILE} is named in samples.txt and is not there"

  if [ "${SOUND}" != "-" ]; then
    NAMED="$(codec "${RECORDING}" a)"
    [ "${NAMED}" = "${SOUND}" ] || fail "${FILE}: ffprobe names the sound '${NAMED}', it is ${SOUND}"
    "${FFMPEG}" -nostdin -v error -y -i "${RECORDING}" -map 0:a:0 -vn -ac 1 -ar 16000 -f s16le "${WORK}/sound.pcm" \
      || fail "${FILE}: the sound was not written out"
    BYTES="$(wc -c < "${WORK}/sound.pcm" | tr -d ' ')"
    if [ "${BYTES}" -lt "${LEAST}" ] || [ "${BYTES}" -gt "${MOST}" ]; then
      fail "${FILE}: ${BYTES} bytes of sound, where six seconds are 192000"
    fi
  fi

  if [ "${PICTURE}" != "-" ]; then
    NAMED="$(codec "${RECORDING}" v)"
    [ "${NAMED}" = "${PICTURE}" ] || fail "${FILE}: ffprobe names the picture '${NAMED}', it is ${PICTURE}"
    rm -rf "${WORK}/frames"
    mkdir "${WORK}/frames"
    "${FFMPEG}" -nostdin -v error -y -i "${RECORDING}" -an \
      -vf "select='eq(n\,0)+gt(scene\,0.3)',scale=160:-2" -fps_mode vfr -q:v 3 "${WORK}/frames/frame-%03d.jpg" \
      || fail "${FILE}: the frames were not written out"
    FRAMES=0
    for FRAME in "${WORK}"/frames/frame-*.jpg; do
      [ -f "${FRAME}" ] || continue
      MAGIC="$(od -An -tx1 -N2 "${FRAME}" | tr -d ' \n')"
      [ "${MAGIC}" = "ffd8" ] || fail "${FILE}: ${FRAME} is not a JPEG"
      FRAMES=$((FRAMES + 1))
    done
    # The first frame and one for each of the two changes of scene.
    [ "${FRAMES}" -ge 3 ] || fail "${FILE}: ${FRAMES} frames, where the scene changes twice"
  fi

  echo "read: ${FILE} (${SOUND}, ${PICTURE})"
  COUNT=$((COUNT + 1))
done < "${SAMPLES}/samples.txt"
[ "${COUNT}" -gt 0 ] || fail "samples.txt names no recording"

# A playlist is not a recording: the program holds nothing that reads one.
if "${FFPROBE}" -v error "${SAMPLES}/playlist.m3u8" > /dev/null 2>&1; then
  fail "ffprobe read a playlist"
fi
echo "refused: a playlist"

# Nor does it hold anything that reaches the network.
if "${FFMPEG}" -nostdin -v error -y -i "http://127.0.0.1:9/recording.mp3" -f s16le "${WORK}/network.pcm" \
  > /dev/null 2>&1; then
  fail "ffmpeg read from the network"
fi
echo "refused: an address on the network"

rm -rf "${WORK}"
echo "launch check passed: ${COUNT} recordings"
