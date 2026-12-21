# build/versions.sh
#
# What every release of this repository is built from, sourced by the
# workflow and by a local run of the scripts in build/. Each source is
# pinned twice: by the tag Renovate follows (the renovate: line) and by the
# commit that tag named when it was pinned. A tag can be moved; the commit
# cannot, and build/prepare-source.sh refuses a tag that names another one.
# A raised tag is a new release of this repository; anything else that
# changes here is a new revision of the release built with it.

# renovate: datasource=github-tags depName=FFmpeg/FFmpeg extractVersion=^n(?<version>\d.*)$
FFMPEG_VERSION="9.1"
FFMPEG_COMMIT="74e4393595cf2b5857f0da925c4e0dd74ea306e5"

# AV1 is decoded by dav1d: FFmpeg's own AV1 decoder works through hardware
# acceleration only, which a server does not have.
# renovate: datasource=github-tags depName=videolan/dav1d
DAV1D_VERSION="1.5.5"
DAV1D_COMMIT="6c7bee685677fd997a431302be4fea8ea4017606"

# The Linux programs are built inside Alpine: its C library, musl, links
# statically, so the programs ask nothing of the server they run on. The
# digest is the image's index, the same for both architectures.
# renovate: datasource=docker depName=alpine
ALPINE_VERSION="3.25.1"
ALPINE_DIGEST="sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e"

# The oldest macOS the programs run on: the floor Gabion already has.
MACOS_FLOOR="13.0"

# The two build tools a macOS machine does not carry; build/macos-tools.sh
# fetches them, each pinned by its version and by the checksum of the file
# fetched. On Linux both come from Alpine's packages, with the image.
#
# meson builds dav1d. The checksum is the one of the wheel on PyPI,
# meson-<version>-py3-none-any.whl.
# renovate: datasource=pypi depName=meson
MESON_VERSION="1.12.1"
MESON_WHEEL_SHA256="930bc7542cbd9f57009e182fd014eba48cf1a0180a7b9006d2d32d8f168d8b02"

# nasm assembles the x86 code of FFmpeg and dav1d; a machine with Apple
# silicon does not need it. The checksum is the one of the release source,
# https://www.nasm.us/pub/nasm/releasebuilds/<version>/nasm-<version>.tar.xz.
# renovate: datasource=github-tags depName=netwide-assembler/nasm versioning=loose extractVersion=^nasm-(?<version>\d+\.\d+(?:\.\d+)?)$
NASM_VERSION="3.02"
NASM_SHA256="87336eba53b4acfe917424ab5d500d2b0054d9f5148d35c2273ccf2cfb712f0d"
