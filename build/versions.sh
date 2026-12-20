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
