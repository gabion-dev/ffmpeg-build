#!/usr/bin/env bash
# build/maven-layout.sh <directory with the archives> <revision> <output directory>
#
# Lays the programs out for the repository of dev.gabion libraries,
# https://maven.gabion.dev/: one component for each platform,
# dev.gabion:ffmpeg-<linux|darwin>-<x64|arm64>:<FFmpeg version>-r<revision>,
# whose jar holds what the platform's archive holds — the two programs,
# the licence texts, the note of the sources, the list of components —
# under dev/gabion/ffmpeg/<platform>/. An application names the jars of
# the platforms it runs on as ordinary dependencies and finds its
# platform's programs on its class path; nothing is fetched when it runs.
#
# Leaves the Maven layout in <output directory>: a jar and a POM for each
# component. The publishing action of the repository adds the checksums
# and uploads it. A published file is never replaced there, so the jar is
# the same bytes whenever it is laid out from the same archives — the same
# order of entries, the same times, the same modes — and a release that
# stopped while it was being published is finished by running its job
# again. Runs on Linux.

set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
. "${HERE}/versions.sh"

ARCHIVES="$(cd "$1" && pwd)"
RECIPE_REVISION="$2"
mkdir -p "$3"
OUT="$(cd "$3" && pwd)"

VERSION="${FFMPEG_VERSION}-r${RECIPE_REVISION}"
REPOSITORY="https://github.com/gabion-dev/ffmpeg-build"
# The time of every entry of a jar, as Gradle gives it to a reproducible
# archive.
ENTRY_TIME="1980-02-01 00:00:00"

WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT

rm -rf "${OUT}/dev"

for PLATFORM in linux-x64 linux-arm64 darwin-x64 darwin-arm64; do
  ARCHIVE="${ARCHIVES}/ffmpeg_${FFMPEG_VERSION}_${PLATFORM/-/_}.tar.gz"
  [ -f "${ARCHIVE}" ] || { echo "ERROR: ${ARCHIVE} is not there" >&2; exit 1; }

  # What the programs ask of the machine, as build/check-binary.sh held
  # them to it.
  case "${PLATFORM}" in
    linux-*) LINKED="statically linked" ;;
    darwin-*) LINKED="linked against nothing but macOS itself, for macOS ${MACOS_FLOOR} and later" ;;
  esac

  ARTIFACT="ffmpeg-${PLATFORM}"
  COMPONENT="${OUT}/dev/gabion/${ARTIFACT}/${VERSION}"
  BASE="${COMPONENT}/${ARTIFACT}-${VERSION}"
  mkdir -p "${COMPONENT}"

  CONTENT="${WORK}/jar-${PLATFORM}"
  PROGRAMS="${CONTENT}/dev/gabion/ffmpeg/${PLATFORM}"
  mkdir -p "${PROGRAMS}" "${CONTENT}/META-INF"
  tar -xzf "${ARCHIVE}" -C "${PROGRAMS}"
  printf 'Manifest-Version: 1.0\r\nImplementation-Title: %s\r\nImplementation-Version: %s\r\n\r\n' \
    "${ARTIFACT}" "${VERSION}" > "${CONTENT}/META-INF/MANIFEST.MF"
  cp "${PROGRAMS}/LICENSE" "${CONTENT}/META-INF/LICENSE"
  cp "${PROGRAMS}/LICENSE.dav1d" "${CONTENT}/META-INF/LICENSE.dav1d"
  find "${CONTENT}" -type f -exec chmod 644 {} +
  chmod 755 "${PROGRAMS}/ffmpeg" "${PROGRAMS}/ffprobe"
  find "${CONTENT}" -exec touch -h -d "${ENTRY_TIME} UTC" {} +
  # The manifest first, as a jar has it; then every file in a fixed order,
  # without directory entries.
  (
    cd "${CONTENT}"
    export TZ=UTC
    zip -q -X -D "${BASE}.jar" META-INF/MANIFEST.MF
    find META-INF dev -type f ! -path META-INF/MANIFEST.MF | LC_ALL=C sort | zip -q -X -D "${BASE}.jar" -@
  )

  cat > "${BASE}.pom" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<project xmlns="http://maven.apache.org/POM/4.0.0" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"
         xsi:schemaLocation="http://maven.apache.org/POM/4.0.0 https://maven.apache.org/xsd/maven-4.0.0.xsd">
  <modelVersion>4.0.0</modelVersion>
  <groupId>dev.gabion</groupId>
  <artifactId>${ARTIFACT}</artifactId>
  <version>${VERSION}</version>
  <packaging>jar</packaging>
  <name>FFmpeg decoder programs for Gabion (${PLATFORM})</name>
  <description>ffmpeg and ffprobe ${FFMPEG_VERSION} for ${PLATFORM}, built with only what the file parser of a Gabion application reads: no network, no devices, ${LINKED}. The programs lie under dev/gabion/ffmpeg/${PLATFORM}/ with their licence texts.</description>
  <url>${REPOSITORY}</url>
  <licenses>
    <license>
      <name>GNU Lesser General Public License, version 2.1 or later</name>
      <url>https://www.gnu.org/licenses/old-licenses/lgpl-2.1.html</url>
      <comments>FFmpeg</comments>
    </license>
    <license>
      <name>BSD 2-Clause License</name>
      <url>https://github.com/videolan/dav1d/blob/${DAV1D_VERSION}/COPYING</url>
      <comments>dav1d, linked into the programs</comments>
    </license>
  </licenses>
  <developers>
    <developer>
      <name>Pikiner, Inc.</name>
      <organization>Pikiner, Inc.</organization>
      <organizationUrl>https://github.com/gabion-dev</organizationUrl>
    </developer>
  </developers>
  <scm>
    <connection>scm:git:${REPOSITORY}.git</connection>
    <developerConnection>scm:git:${REPOSITORY}.git</developerConnection>
    <url>${REPOSITORY}</url>
    <tag>n${FFMPEG_VERSION}-r${RECIPE_REVISION}</tag>
  </scm>
</project>
EOF
  echo "laid out ${ARTIFACT} ${VERSION}"
done
