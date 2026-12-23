#!/bin/sh
# build/launch-check.sh <directory with ffmpeg and ffprobe> <version> <samples>
#
# The launch check of the released programs, on a machine of their own
# system and architecture: they must say the version of the release and
# do what Gabion's file parser has them do with every recording and
# every still picture of build/make-samples.sh —
#
#   ffprobe  names the sound and the picture of the file;
#   ffmpeg   writes the sound of a recording out as 16-bit mono samples
#            at 16 kHz, and its picture as JPEG frames taken where the
#            scene changes;
#   ffmpeg   writes a still picture out as one JPEG, and as PAM — every
#            sample as it was decoded — in the size the picture has: a
#            photograph stored in tiles comes out whole, and a picture
#            that was encoded without loss comes out as the very
#            picture that went in;
#
# and they must refuse what they are built not to read: a playlist, and
# an address on the network.
#
# ffmpeg is asked to say errors only (-v error), and a sample it says
# anything about is not read: a program that lacks a part it needs can
# still end well and write something out.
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

# written <file> <what was to be written out> <ffmpeg and its arguments…>
# The program must end well and say nothing.
written() {
  NAME="$1"
  WHAT="$2"
  shift 2
  if ! "$@" 2> "${WORK}/said"; then
    cat "${WORK}/said" >&2
    fail "${NAME}: ${WHAT} was not written out"
  fi
  if [ -s "${WORK}/said" ]; then
    head -n 20 "${WORK}/said" >&2
    fail "${NAME}: ffmpeg wrote ${WHAT} out and said the above"
  fi
}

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
    written "${FILE}" "the sound" \
      "${FFMPEG}" -nostdin -v error -y -i "${RECORDING}" -map 0:a:0 -vn -ac 1 -ar 16000 -f s16le "${WORK}/sound.pcm"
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
    written "${FILE}" "the frames" \
      "${FFMPEG}" -nostdin -v error -y -i "${RECORDING}" -an \
      -vf "select='eq(n\,0)+gt(scene\,0.3)',scale=160:-2" -fps_mode vfr -q:v 3 "${WORK}/frames/frame-%03d.jpg"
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

PICTURES=0
while read -r FILE CODEC FORMAT WIDTH HEIGHT SUM OCTETS; do
  PICTURE="${SAMPLES}/${FILE}"
  [ -f "${PICTURE}" ] || fail "${FILE} is named in pictures.txt and is not there"

  # The format the parser names for a picture it knows the kind of;
  # otherwise the program finds out itself.
  if [ "${FORMAT}" = "-" ]; then
    AS=""
  else
    AS="-f ${FORMAT}"
  fi

  # shellcheck disable=SC2086
  NAMED="$("${FFPROBE}" -v error ${AS} -select_streams v:0 -show_entries stream=codec_name \
    -of default=noprint_wrappers=1:nokey=1 "${PICTURE}" | head -n 1)"
  [ "${NAMED}" = "${CODEC}" ] || fail "${FILE}: ffprobe names the picture '${NAMED}', it is ${CODEC}"

  # shellcheck disable=SC2086
  written "${FILE}" "the picture as JPEG" \
    "${FFMPEG}" -nostdin -v error -y ${AS} -i "${PICTURE}" -frames:v 1 -q:v 3 -f image2 "${WORK}/picture.jpg"
  MAGIC="$(od -An -tx1 -N2 "${WORK}/picture.jpg" | tr -d ' \n')"
  [ "${MAGIC}" = "ffd8" ] || fail "${FILE}: what was written out is not a JPEG"

  # shellcheck disable=SC2086
  written "${FILE}" "the picture as PAM" \
    "${FFMPEG}" -nostdin -v error -y ${AS} -i "${PICTURE}" -frames:v 1 -c:v pam -f image2 "${WORK}/picture.pam"
  # A PAM file begins with its size in words: P7, WIDTH …, HEIGHT ….
  SIZE="$(head -n 3 "${WORK}/picture.pam" | tr '\n' ' ')"
  [ "${SIZE}" = "P7 WIDTH ${WIDTH} HEIGHT ${HEIGHT} " ] \
    || fail "${FILE}: the picture came out as '${SIZE}', it is ${WIDTH}x${HEIGHT}"
  if [ "${SUM}" != "-" ]; then
    # The checksum and the number of bytes, as cksum says them of what it
    # is given to read.
    # shellcheck disable=SC2046
    set -- $(cksum < "${WORK}/picture.pam")
    [ "$1 $2" = "${SUM} ${OCTETS}" ] \
      || fail "${FILE}: cksum says '$1 $2' of the picture that came out and '${SUM} ${OCTETS}' of the one that went in"
  fi

  echo "read: ${FILE} (${CODEC}, ${WIDTH}x${HEIGHT})"
  PICTURES=$((PICTURES + 1))
done < "${SAMPLES}/pictures.txt"
[ "${PICTURES}" -gt 0 ] || fail "pictures.txt names no picture"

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
echo "launch check passed: ${COUNT} recordings, ${PICTURES} pictures"
