#!/usr/bin/env bash
# build/macos-tools.sh <directory>
#
# Puts into <directory>/bin the two build tools a macOS machine does not
# carry, in the versions of build/versions.sh and each checked against the
# checksum pinned there:
#
#   meson — builds dav1d; the wheel from PyPI, in a Python environment of
#           its own under <directory>;
#   nasm  — assembles the x86 code of FFmpeg and dav1d; built from its
#           release source, on an Intel machine only.
#
# No package manager is asked, so the tools are the same ones on every
# machine and on both architectures. The compiler, make, ninja and
# pkg-config are the machine's own. The caller puts <directory>/bin on
# the PATH before build/build.sh.

set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
. "${HERE}/versions.sh"

[ "$(uname -s)" = Darwin ] \
  || { echo "ERROR: the tools are fetched on macOS; elsewhere the distribution has them" >&2; exit 1; }

mkdir -p "$1"
TOOLS="$(cd "$1" && pwd)"
mkdir -p "${TOOLS}/bin"

for TOOL in cc make ninja pkg-config python3 curl; do
  command -v "${TOOL}" > /dev/null \
    || { echo "ERROR: ${TOOL} is not on this machine; the build needs it" >&2; exit 1; }
done

echo "== meson ${MESON_VERSION}"
python3 -m venv "${TOOLS}/python"
printf 'meson==%s --hash=sha256:%s\n' "${MESON_VERSION}" "${MESON_WHEEL_SHA256}" > "${TOOLS}/meson.txt"
"${TOOLS}/python/bin/python" -m pip install --disable-pip-version-check --no-deps \
  --only-binary :all: --require-hashes --requirement "${TOOLS}/meson.txt"
ln -sf "${TOOLS}/python/bin/meson" "${TOOLS}/bin/meson"
"${TOOLS}/bin/meson" --version

case "$(uname -m)" in
  x86_64)
    echo "== nasm ${NASM_VERSION}"
    WORK="$(mktemp -d)"
    ARCHIVE="nasm-${NASM_VERSION}.tar.xz"
    curl --fail --silent --show-error --location --retry 3 --output "${WORK}/${ARCHIVE}" \
      "https://www.nasm.us/pub/nasm/releasebuilds/${NASM_VERSION}/${ARCHIVE}"
    echo "${NASM_SHA256}  ${WORK}/${ARCHIVE}" | shasum -a 256 --check
    tar -xJf "${WORK}/${ARCHIVE}" -C "${WORK}"
    cd "${WORK}/nasm-${NASM_VERSION}"
    ./configure --prefix="${TOOLS}"
    make -j"$(getconf _NPROCESSORS_ONLN)"
    make install
    "${TOOLS}/bin/nasm" --version
    ;;
  arm64) ;;
  *) echo "ERROR: the programs are built for x64 and arm64, not for $(uname -m)" >&2; exit 1 ;;
esac
