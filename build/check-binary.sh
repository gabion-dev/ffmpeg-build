#!/usr/bin/env bash
# build/check-binary.sh <directory with ffmpeg and ffprobe> <version>
#
# What a built program is held to before it is packed, on the machine
# that built it: what it asks of the machine it will run on, what it says
# of itself, and under which licence it stands.
#
#   Linux — static: no program interpreter and no library to find. A
#           program that needs one would start on the build machine and
#           fail on a server that lacks it.
#   macOS — nothing but what macOS itself is made of (Apple ships no
#           static system library), and no macOS newer than the floor of
#           build/versions.sh.
#
# A build that came out otherwise is stopped here: a release whose
# programs look built and do not start elsewhere is the one outcome this
# repository exists to prevent.

set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
. "${HERE}/versions.sh"

DIRECTORY="$(cd "$1" && pwd)"
VERSION="$2"

fail() {
  echo "ERROR: $*" >&2
  exit 1
}

for NAME in ffmpeg ffprobe; do
  PROGRAM="${DIRECTORY}/${NAME}"
  [ -x "${PROGRAM}" ] || fail "${NAME} is not there, or cannot be run"

  case "$(uname -s)" in
    Linux)
      # Counted, not grep -q: under pipefail a grep that leaves early
      # would fail the pipeline through readelf's SIGPIPE.
      [ "$(readelf -l "${PROGRAM}" | grep -c 'INTERP')" = "0" ] \
        || fail "${NAME} asks for a program interpreter: it is not static"
      [ "$(readelf -d "${PROGRAM}" | grep -c '(NEEDED)')" = "0" ] \
        || fail "${NAME} needs libraries of the machine: $(readelf -d "${PROGRAM}" | grep '(NEEDED)' | tr '\n' ' ')"
      ;;
    Darwin)
      LIBRARIES="$(otool -L "${PROGRAM}" | tail -n +2 | awk '{print $1}' | sort -u)"
      echo "${NAME} links: $(echo "${LIBRARIES}" | tr '\n' ' ')"
      for LIBRARY in ${LIBRARIES}; do
        case "${LIBRARY}" in
          /usr/lib/*|/System/Library/*) ;;
          *) fail "${NAME} links ${LIBRARY}, which is not a part of macOS" ;;
        esac
      done
      MINIMUM="$(otool -l "${PROGRAM}" | awk '/LC_BUILD_VERSION/ {found = 1} found && $1 == "minos" {print $2; exit}')"
      [ "${MINIMUM}" = "${MACOS_FLOOR}" ] \
        || fail "${NAME} needs macOS ${MINIMUM:-unknown}, the floor is ${MACOS_FLOOR}"
      ;;
    *) fail "the programs are checked on Linux and macOS" ;;
  esac

  SAID="$("${PROGRAM}" -hide_banner -version)"
  case "${SAID}" in
    "${NAME} version ${VERSION} "*) ;;
    *) fail "${NAME} says '$(echo "${SAID}" | head -n 1)', the release is ${VERSION}" ;;
  esac
  for SWITCH in enable-gpl enable-version3 enable-nonfree; do
    case "${SAID}" in
      *"--${SWITCH}"*) fail "${NAME} was configured with --${SWITCH}" ;;
    esac
  done

  LICENCE="$("${PROGRAM}" -hide_banner -L)"
  case "${LICENCE}" in
    *"GNU Lesser General Public"*"version 2.1 of the License"*) ;;
    *) fail "${NAME} does not say it is under the LGPL 2.1 or later" ;;
  esac
  echo "${NAME}: $(echo "${SAID}" | head -n 1)"
done

# No way in but a file on the disk.
PROTOCOLS="$("${DIRECTORY}/ffmpeg" -hide_banner -protocols | grep '^  ' | sort -u | tr -d ' \n')"
[ "${PROTOCOLS}" = "file" ] || fail "ffmpeg reads from more than files: ${PROTOCOLS}"
