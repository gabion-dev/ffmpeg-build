#!/usr/bin/env bash
# build/central-bundle.sh <directory with the archives> <revision> <output directory>
#
# Lays out what Maven Central takes: one component for each platform,
# dev.gabion:ffmpeg-<linux|darwin>-<x64|arm64>:<FFmpeg version>-r<revision>,
# whose jar holds what the platform's archive holds — the two programs,
# the licence texts, the note of the sources, the list of components —
# under dev/gabion/ffmpeg/<platform>/. An application names the jars of
# the platforms it runs on as ordinary dependencies and finds its
# platform's programs on its class path; nothing is fetched when it runs.
#
# Central takes a component only whole: the jar, a POM, a jar of sources
# and one of documentation, a signature and checksums for each. There is
# no Java here, so the sources are this recipe — what turns FFmpeg's
# source into these programs — and the documentation says where to look.
#
# Leaves <output directory>/layout (the components, as Central reads
# them) and <output directory>/central-bundle.zip (the same, packed for
# upload). Signing needs SIGNING_KEY, the armored private key, and
# SIGNING_PASSWORD, its passphrase, in the environment; Central refuses
# an unsigned file, so nothing is laid out without them. Runs on Linux.

set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
RECIPE="$(cd "${HERE}/.." && pwd)"
. "${HERE}/versions.sh"

ARCHIVES="$(cd "$1" && pwd)"
RECIPE_REVISION="$2"
mkdir -p "$3"
OUT="$(cd "$3" && pwd)"

VERSION="${FFMPEG_VERSION}-r${RECIPE_REVISION}"
REPOSITORY="https://github.com/gabion-dev/ffmpeg-build"

if [ -z "${SIGNING_KEY:-}" ] || [ -z "${SIGNING_PASSWORD:-}" ]; then
  echo "ERROR: SIGNING_KEY and SIGNING_PASSWORD are not set: Central refuses unsigned files" >&2
  exit 1
fi

WORK="$(mktemp -d)"
export GNUPGHOME="${WORK}/gnupg"
mkdir -m 700 "${GNUPGHOME}"
gpg --batch --quiet --import <<<"${SIGNING_KEY}"

sign() {
  gpg --batch --yes --quiet --pinentry-mode loopback --passphrase-fd 3 \
    --armor --detach-sign --output "$1.asc" "$1" 3<<<"${SIGNING_PASSWORD}"
}

rm -rf "${OUT}/layout" "${OUT}/central-bundle.zip"

# The recipe, as the sources of every component.
mkdir -p "${WORK}/sources"
cp -R "${RECIPE}/build" "${RECIPE}/README.md" "${RECIPE}/LICENSE" "${WORK}/sources/"
mkdir -p "${WORK}/sources/.github/workflows"
cp "${RECIPE}/.github/workflows/build.yml" "${WORK}/sources/.github/workflows/"

mkdir -p "${WORK}/documentation"
cat > "${WORK}/documentation/README.txt" <<EOF
This component holds programs, not a Java library: ffmpeg and ffprobe
${FFMPEG_VERSION}, built by revision ${RECIPE_REVISION} of the recipe at
${REPOSITORY}. What they read and how they were built is said in the
README of that repository, at the tag n${FFMPEG_VERSION}-r${RECIPE_REVISION}.
EOF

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
  COMPONENT="${OUT}/layout/dev/gabion/${ARTIFACT}/${VERSION}"
  BASE="${COMPONENT}/${ARTIFACT}-${VERSION}"
  mkdir -p "${COMPONENT}"

  CONTENT="${WORK}/jar-${PLATFORM}"
  mkdir -p "${CONTENT}/dev/gabion/ffmpeg/${PLATFORM}" "${CONTENT}/META-INF"
  tar -xzf "${ARCHIVE}" -C "${CONTENT}/dev/gabion/ffmpeg/${PLATFORM}"
  printf 'Manifest-Version: 1.0\r\nImplementation-Title: %s\r\nImplementation-Version: %s\r\n\r\n' \
    "${ARTIFACT}" "${VERSION}" > "${CONTENT}/META-INF/MANIFEST.MF"
  cp "${CONTENT}/dev/gabion/ffmpeg/${PLATFORM}/LICENSE" "${CONTENT}/META-INF/LICENSE"
  cp "${CONTENT}/dev/gabion/ffmpeg/${PLATFORM}/LICENSE.dav1d" "${CONTENT}/META-INF/LICENSE.dav1d"
  # The manifest first, as a jar has it; then everything else.
  (cd "${CONTENT}" && zip -q -X "${BASE}.jar" META-INF/MANIFEST.MF && zip -q -X -r "${BASE}.jar" META-INF dev)

  cp "${CONTENT}/dev/gabion/ffmpeg/${PLATFORM}/SOURCE" "${WORK}/sources/SOURCE"
  (cd "${WORK}/sources" && zip -q -X -r "${BASE}-sources.jar" .)
  (cd "${WORK}/documentation" && zip -q -X -r "${BASE}-javadoc.jar" .)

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
  </scm>
</project>
EOF

  for FILE in "${BASE}.jar" "${BASE}-sources.jar" "${BASE}-javadoc.jar" "${BASE}.pom"; do
    sign "${FILE}"
    md5sum "${FILE}" | cut -d ' ' -f 1 > "${FILE}.md5"
    sha1sum "${FILE}" | cut -d ' ' -f 1 > "${FILE}.sha1"
  done
  echo "laid out ${ARTIFACT} ${VERSION}"
done

(cd "${OUT}/layout" && zip -q -X -r "${OUT}/central-bundle.zip" dev)
rm -rf "${WORK}"
ls -l "${OUT}/central-bundle.zip"
