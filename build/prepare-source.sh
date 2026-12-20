#!/usr/bin/env bash
# build/prepare-source.sh <output directory>
#
# Fetches the sources a release is built from — FFmpeg and dav1d at the
# tags of build/versions.sh — into <output directory>/ffmpeg and
# <output directory>/dav1d, and refuses a tag that no longer names the
# commit pinned beside it. Nothing is patched: the programs are FFmpeg's
# and dav1d's own code, configured by build/build.sh.
#
# Runs on the machine that has git — the runner, a developer machine —
# before the build, which itself needs no network.

set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
. "${HERE}/versions.sh"

OUT="$1"
mkdir -p "${OUT}"
OUT="$(cd "${OUT}" && pwd)"

# fetch <directory> <repository> <tag> <commit>
fetch() {
  local directory="$1" repository="$2" tag="$3" commit="$4" actual
  rm -rf "${OUT:?}/${directory}"
  git -c advice.detachedHead=false clone --quiet --depth 1 --branch "${tag}" \
    "https://github.com/${repository}.git" "${OUT}/${directory}"
  actual="$(git -C "${OUT}/${directory}" rev-parse HEAD)"
  if [ "${actual}" != "${commit}" ]; then
    echo "ERROR: ${repository} tag ${tag} names commit ${actual}," \
      "build/versions.sh pins ${commit}" >&2
    exit 1
  fi
  echo "${repository} ${tag} at ${actual}"
}

fetch ffmpeg FFmpeg/FFmpeg "n${FFMPEG_VERSION}" "${FFMPEG_COMMIT}"
fetch dav1d videolan/dav1d "${DAV1D_VERSION}" "${DAV1D_COMMIT}"

# The licence FFmpeg is under depends on how it is configured; without the
# switches build/build.sh never passes it is the LGPL, version 2.1 or
# later. The text the release carries must be in the source.
for TEXT in ffmpeg/COPYING.LGPLv2.1 dav1d/COPYING; do
  [ -s "${OUT}/${TEXT}" ] || { echo "ERROR: ${TEXT} is not in the source" >&2; exit 1; }
done
