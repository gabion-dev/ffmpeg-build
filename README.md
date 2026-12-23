# ffmpeg-build (Linux and macOS, x64 / arm64)

`ffmpeg` and `ffprobe` built from [FFmpeg](https://ffmpeg.org)'s release tags
with only what the file parser of a [Gabion](https://github.com/gabion-dev)
application reads: recordings and video that somebody uploaded, turned into
sound for a speech recogniser and into frames for a model that sees
pictures; and the still pictures the parser has no reader of its own for —
photographs in HEIC and the JPEG 2000 pages of scanned documents. A Gabion
application takes the programs as ordinary Maven dependencies; the programs
do not need Gabion.

This project is not affiliated with, endorsed by, or sponsored by the FFmpeg
project or the dav1d authors.

## Why a build of our own

FFmpeg publishes source code only. A program that is handed files nobody
vouches for should hold no more than it is asked to do, so the build starts
from nothing (`--disable-everything`) and adds what
[`build/components.sh`](build/components.sh) names:

- **in** — files on the disk, and nothing else, as the way in; the
  containers and codecs people record in (MP4/MOV, Matroska/WebM, MP3, WAV,
  Ogg, FLAC, AAC, ASF, AVI, AMR, MPEG streams and the bare streams they
  carry, AIFF; H.264, HEVC, VP8, VP9, AV1, MPEG-4, MPEG-1/2, Motion JPEG,
  WMV, Theora, ProRes and the sound that goes with them); still pictures in
  HEIC, put together from their tiles, and in JPEG 2000;
- **out** — 16-bit PCM, JPEG pictures, and PAM: a picture as it was
  decoded, every sample and the transparency with them;
- **not there** — the network, devices, playlists, every other format,
  every other encoder, and any library the build machine happens to have
  (`--disable-autodetect`).

What is not compiled in cannot be reached by a file, whatever command line
the program is given. `components.txt` in every release lists everything
that is.

AV1 is decoded by [dav1d](https://github.com/videolan/dav1d), linked
in statically: FFmpeg's own AV1 decoder works through hardware
acceleration.

The Linux programs are built inside Alpine and linked statically, so they
ask nothing of the server they run on — no library, no version of the C
library. The macOS programs link nothing but macOS itself and name macOS 13
as the oldest they run on.

## Releases

A release tag is `n<FFmpeg version>-r<revision>`, for example `n9.1-r1`:
FFmpeg 9.1, revision 1 of this recipe for it. A new dav1d, a new build image
or a changed list of components for the same FFmpeg release is a new
revision; a published revision is never rebuilt. The programs say
`<FFmpeg version>-gabion-r<revision>` for their version.

Each release has four archives, each with a `.sha256` file next to it:

- `ffmpeg_<version>_linux_x64.tar.gz` — Linux x64, static
- `ffmpeg_<version>_linux_arm64.tar.gz` — Linux ARM64, static
- `ffmpeg_<version>_darwin_x64.tar.gz` — macOS 13+, Intel
- `ffmpeg_<version>_darwin_arm64.tar.gz` — macOS 13+, Apple Silicon

An archive holds `ffmpeg`, `ffprobe`, the licence texts `LICENSE` (FFmpeg)
and `LICENSE.dav1d`, `SOURCE` — the tags and commits the programs were
built from — and `components.txt`.

The same programs are in the repository of `dev.gabion` libraries,
https://maven.gabion.dev/, one component a platform, under
`dev/gabion/ffmpeg/<platform>/` inside the jar:

```
dev.gabion:ffmpeg-linux-x64:<FFmpeg version>-r<revision>
dev.gabion:ffmpeg-linux-arm64:<FFmpeg version>-r<revision>
dev.gabion:ffmpeg-darwin-x64:<FFmpeg version>-r<revision>
dev.gabion:ffmpeg-darwin-arm64:<FFmpeg version>-r<revision>
```

The archives and the jars carry a build provenance attestation:

```sh
gh attestation verify ffmpeg_9.1_linux_x64.tar.gz --repo gabion-dev/ffmpeg-build
```

## How a release is made

The workflow [Build FFmpeg](.github/workflows/build.yml) runs by hand from
the Actions tab with the revision. The FFmpeg and dav1d it builds are the
ones [`build/versions.sh`](build/versions.sh) pins, each by its tag and by
the commit that tag names. The scripts in [`build/`](build/) do the work, in
the workflow and on a developer machine alike:

1. `prepare-source.sh` clones both tags and refuses a tag that names
   another commit than the pinned one;
2. `build.sh` builds dav1d and then FFmpeg on a machine of the target's own
   system and architecture — Linux inside the pinned Alpine image, macOS
   with the meson and nasm `macos-tools.sh` fetches, pinned in
   `build/versions.sh` by version and checksum — stops if a named component
   is not in the configuration or the configuration is not under the LGPL
   2.1 or later, and packs the archive;
3. `check-binary.sh` holds each program to what it may ask of the machine
   it runs on: on Linux no interpreter and no library, on macOS nothing
   outside macOS and no newer macOS than the floor; and to reading from
   files only;
4. `make-samples.sh` makes a recording of every container and codec that
   something free encodes, with the FFmpeg of the distribution, and the
   still pictures: a photograph in HEIC, whole and cut into tiles by
   `heif-enc` of libheif, and JPEG 2000 encoded without loss;
5. `launch-check.sh` starts the programs on a machine of their own system
   and architecture: they must say the release's version, name the sound
   and the picture of every recording, write the sound out as PCM and the
   frames where the scene changes as JPEG, write every still picture out
   as JPEG and as PAM in the size it has — a picture encoded without loss
   sample for sample as it went in — say nothing of any of them that is
   an error, and refuse a playlist and a network address. Linux x64 and
   ARM64 run on the runner and in clean Ubuntu, Debian, Rocky Linux,
   Fedora, Amazon Linux and Alpine containers; macOS on 15 and 26, Apple
   Silicon and Intel;
6. `maven-layout.sh` lays the programs out as the Maven components, the
   jars byte for byte the same whenever they are laid out from the same
   archives.

Only then, and only when the run was started with `publish: yes` from
`main`, is the release published: the components go to
https://maven.gabion.dev/ with the repository's publishing action, signed in
to AWS with GitHub's OIDC token, and the GitHub release is created after
them. A published file is never replaced there, so a release that stopped
anywhere is finished with "Re-run failed jobs": what is published already is
passed over. A run with `publish: no` builds and checks, and leaves nothing
behind.

## Source and licence

FFmpeg, configured as it is here — without `--enable-gpl`,
`--enable-version3` or `--enable-nonfree` — is under the GNU Lesser General
Public License, version 2.1 or later; dav1d is under the BSD 2-Clause
License. Both texts are inside every archive and every jar. The programs are
built from the unchanged sources of the pinned tags; this repository is the
complete recipe that turns those sources into the released programs.

The scripts and workflow of this repository are under the
[GNU Lesser General Public License, version 2.1](LICENSE) as well.
