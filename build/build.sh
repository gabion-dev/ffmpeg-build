#!/usr/bin/env bash
# build/build.sh <prepared source> <revision> <output directory>
#
# Builds ffmpeg and ffprobe for the machine it runs on — its system and
# its architecture — from the source build/prepare-source.sh left, and
# packs them: ffmpeg_<version>_<linux|darwin>_<x64|arm64>.tar.gz holding
# the two programs, the licence texts of what is in them, a note of the
# sources and the list of what of FFmpeg was built in. The archive gets a
# .sha256 file.
#
# The programs carry only the components of build/components.sh: the
# configuration starts from nothing, takes no library the machine happens
# to have (--disable-autodetect), no network and no devices. That switch
# still takes the character set conversion of the C library where
# configure finds one, as it does inside Alpine; --disable-iconv keeps it
# out, on every platform alike. dav1d is built first, as a static
# library, and is the one library linked in.
#
# On Linux the script runs inside Alpine (the workflow starts it there):
# musl links statically, so the programs need nothing from the server. On
# macOS they link nothing but macOS itself and run from the macOS of
# build/versions.sh on. build/check-binary.sh holds the build to both
# before anything is packed.
#
# The machine brings a C compiler, make, pkg-config, meson with ninja
# and, for x64, nasm; on macOS build/macos-tools.sh fetches the two of
# them the machine does not carry.
#
# Written for the bash of macOS as well: no arrays read from commands, no
# case conversion in expansions.

set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
. "${HERE}/versions.sh"
. "${HERE}/components.sh"

SOURCE="$(cd "$1" && pwd)"
RECIPE_REVISION="$2"
mkdir -p "$3"
OUT="$(cd "$3" && pwd)"

case "$(uname -s)" in
  Linux) OS=linux ;;
  Darwin) OS=darwin ;;
  *) echo "ERROR: the programs are built on Linux and macOS, not on $(uname -s)" >&2; exit 1 ;;
esac
case "$(uname -m)" in
  x86_64|amd64) ARCH=x64 ;;
  aarch64|arm64) ARCH=arm64 ;;
  *) echo "ERROR: the programs are built for x64 and arm64, not for $(uname -m)" >&2; exit 1 ;;
esac

JOBS="$(getconf _NPROCESSORS_ONLN)"
WORK="$(mktemp -d)"
PREFIX="${WORK}/prefix"
STAGE="${WORK}/stage"
mkdir -p "${PREFIX}" "${STAGE}"

if [ "${OS}" = darwin ]; then
  # Without a deployment target the programs would need the macOS of the
  # machine that built them.
  export MACOSX_DEPLOYMENT_TARGET="${MACOS_FLOOR}"
  # The archive holds the files and not the notes macOS keeps beside them.
  export COPYFILE_DISABLE=1
fi

echo "== dav1d ${DAV1D_VERSION}"
meson setup "${WORK}/dav1d" "${SOURCE}/dav1d" \
  --prefix="${PREFIX}" --libdir=lib --buildtype=release --default-library=static \
  -Denable_tools=false -Denable_tests=false -Denable_examples=false -Denable_docs=false
meson compile -C "${WORK}/dav1d"
meson install -C "${WORK}/dav1d"

echo "== FFmpeg ${FFMPEG_VERSION}"
mkdir "${WORK}/ffmpeg"
cd "${WORK}/ffmpeg"

STATIC=""
if [ "${OS}" = linux ]; then
  STATIC="--extra-ldflags=-static"
fi

# shellcheck disable=SC2046
PKG_CONFIG_PATH="${PREFIX}/lib/pkgconfig" "${SOURCE}/ffmpeg/configure" \
  --prefix="${PREFIX}" \
  --extra-version="gabion-r${RECIPE_REVISION}" \
  --pkg-config-flags=--static \
  --disable-everything \
  --disable-autodetect \
  --disable-iconv \
  --disable-network \
  --disable-avdevice \
  --disable-doc \
  --disable-debug \
  --disable-ffplay \
  --enable-static \
  --disable-shared \
  --enable-libdav1d \
  ${STATIC} \
  $(component_arguments) | tee "${WORK}/configure.log"

# The licence follows from the switches: a switch that made it anything
# but this one stops the build here.
grep -qx 'License: LGPL version 2.1 or later' "${WORK}/configure.log" \
  || { echo "ERROR: the configuration is not under the LGPL 2.1 or later" >&2; exit 1; }

# A component configure did not know is only a warning there.
MISSING=""
for MACRO in $(component_macros); do
  grep -qx "#define ${MACRO} 1" config_components.h || MISSING="${MISSING} ${MACRO}"
done
if [ -n "${MISSING}" ]; then
  echo "ERROR: named in build/components.sh and not in the configuration:${MISSING}" >&2
  exit 1
fi

# Everything of FFmpeg the programs carry: what was named and what it pulled in.
# The list is the same file on every platform, so it is put in the order
# of the bytes: sort follows the language of the machine otherwise, and
# macOS and Alpine place a digit and an underscore differently.
grep -E '^#define CONFIG_[A-Z0-9_]+_(PROTOCOL|DEMUXER|MUXER|DECODER|ENCODER|PARSER|BSF|FILTER|HWACCEL|INDEV|OUTDEV) 1$' \
  config_components.h \
  | sed -e 's/^#define CONFIG_//' -e 's/ 1$//' \
  | LC_ALL=C tr '[:upper:]' '[:lower:]' \
  | LC_ALL=C sort > "${STAGE}/components.txt"

# FFmpeg names its version by what git says of the source, or by REVISION
# when make has one — and make takes one from the environment as well. The
# version of the tag is given on the command line, which is stronger than
# both, so that every build of one release says the same.
make -j"${JOBS}" REVISION="${FFMPEG_VERSION}"

cp ffmpeg ffprobe "${STAGE}/"
chmod 755 "${STAGE}/ffmpeg" "${STAGE}/ffprobe"
cp "${SOURCE}/ffmpeg/COPYING.LGPLv2.1" "${STAGE}/LICENSE"
cp "${SOURCE}/dav1d/COPYING" "${STAGE}/LICENSE.dav1d"
cat > "${STAGE}/SOURCE" <<EOF
ffmpeg and ffprobe ${FFMPEG_VERSION}, built by revision ${RECIPE_REVISION} of the recipe at
https://github.com/gabion-dev/ffmpeg-build (tag n${FFMPEG_VERSION}-r${RECIPE_REVISION}).

FFmpeg  https://github.com/FFmpeg/FFmpeg  tag n${FFMPEG_VERSION}  commit ${FFMPEG_COMMIT}
        LGPL, version 2.1 or later: LICENSE
dav1d   https://github.com/videolan/dav1d  tag ${DAV1D_VERSION}  commit ${DAV1D_COMMIT}
        BSD 2-Clause: LICENSE.dav1d

The programs are these sources, unchanged, configured and built by
build/build.sh of the recipe. components.txt lists everything of FFmpeg
that is built in.
EOF

bash "${HERE}/check-binary.sh" "${STAGE}" "${FFMPEG_VERSION}-gabion-r${RECIPE_REVISION}"

ARCHIVE="ffmpeg_${FFMPEG_VERSION}_${OS}_${ARCH}.tar.gz"
tar -czf "${OUT}/${ARCHIVE}" -C "${STAGE}" ffmpeg ffprobe LICENSE LICENSE.dav1d SOURCE components.txt
cd "${OUT}"
if command -v sha256sum > /dev/null; then
  sha256sum "${ARCHIVE}" > "${ARCHIVE}.sha256"
else
  shasum -a 256 "${ARCHIVE}" > "${ARCHIVE}.sha256"
fi
echo "packed ${ARCHIVE}"
ls -l "${STAGE}"
