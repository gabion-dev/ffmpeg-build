# build/components.sh
#
# Everything of FFmpeg that is built into the programs — and nothing else
# is: the build starts from --disable-everything. A program that reads
# files nobody vouches for carries only the readers it is asked to have;
# what is not compiled in cannot be reached by a file, whatever the
# command line says. The names are FFmpeg's own (configure --list-…).
#
# The build refuses to go on when one of these did not make it into the
# configuration (a misspelt name is only a warning to configure), and the
# release publishes the full list configure arrived at — these and what
# they pull in — as components.txt.

# Where a recording or a picture comes from: a file on the disk. No
# network, no pipes, no devices: a playlist cannot make the program fetch
# anything.
PROTOCOLS="file"

# An MPEG program stream does not say what its pictures are encoded with,
# and a transport stream does not always: FFmpeg finds out by trying the
# readers of the bare streams on what is inside (fmt_id_type in
# libavformat/demux.c). Without them it takes the pictures for whatever
# reader is left. These are the ones of that list whose streams the
# programs decode; aac and mp3, also of that list, are containers below.
STREAM_DEMUXERS="mpegvideo h264 hevc m4v ac3 eac3 loas"

# Containers: MP4/MOV/M4A/3GP, Matroska/WebM, MP3, WAV, Ogg (Vorbis, Opus,
# Theora), FLAC, raw AAC, ASF (WMA/WMV), AVI, AMR, MPEG program and
# transport streams, AIFF.
#
# A JPEG 2000 picture — the pages of a scanned document are stored as
# these — is read by image_j2k_pipe: the one file it is given, whole.
# image2, which is not here, would take a file name for a pattern and
# open the other files it matches. No parser of JPEG 2000 is named
# either: a parser cuts a stream of many pictures apart, and without one
# the file reaches the decoder as the one picture it is (ff_img_read_packet
# in libavformat/img2dec.c).
#
# A photograph in HEIC is a container of the list above (mov) with HEVC
# inside.
DEMUXERS="mov matroska mp3 wav ogg flac aac asf avi amr mpegps mpegts aiff
  image_j2k_pipe
  ${STREAM_DEMUXERS}"

# Sound.
AUDIO_DECODERS="mp3float mp2float aac aac_latm opus vorbis flac alac
  pcm_s16le pcm_s16be pcm_s24le pcm_s24be pcm_s32le pcm_f32le pcm_u8 pcm_mulaw pcm_alaw
  adpcm_ms adpcm_ima_wav gsm_ms amrnb amrwb wmav1 wmav2 wmapro ac3 eac3"

# Pictures. AV1 through dav1d (build/versions.sh says why). JPEG 2000 is
# FFmpeg's own decoder.
VIDEO_DECODERS="h264 hevc vp8 vp9 libdav1d mpeg4 h263 msmpeg4v2 msmpeg4v3
  mpeg1video mpeg2video mjpeg wmv1 wmv2 wmv3 vc1 theora prores jpeg2000"

# A reader that hands a file on in pieces of any length leaves it to the
# parser of the codec to find where a frame begins. The reader of AMR is
# one of these (need_parsing in libavformat/amr.c), and configure does
# not bring the parser with it: without amr here the wide-band decoder is
# given pieces that are no frames and writes noise.
PARSERS="aac aac_latm ac3 amr av1 flac h263 h264 hevc mjpeg mpeg4video mpegaudio mpegvideo
  opus vorbis vp8 vp9 vc1"

BITSTREAM_FILTERS="extract_extradata vp9_superframe_split"

# What the programs do with what they decoded: bring sound to one rate and
# one channel, pick the frames where the picture changes, scale them and
# say when each was shown — and put a photograph together from the tiles
# a telephone stores it in (HEIC). ffmpeg builds that last graph itself,
# out of xstack, for a file that holds a grid of tiles
# (istg_parse_tile_grid in fftools/ffmpeg_demux.c); the filters that cut
# the edge of the grid off and turn the picture upright are the ones
# configure gives the program in any case.
FILTERS="aresample scale select showinfo xstack"

# What comes out: raw 16-bit samples, JPEG pictures, and PAM — a picture
# as it was decoded, every sample and the transparency with them, for
# the pictures of a document, which its reader needs unchanged. PAM asks
# for no library; PNG would ask for zlib.
ENCODERS="pcm_s16le mjpeg pam"
MUXERS="pcm_s16le image2"

# The arguments of configure that name the components.
component_arguments() {
  local kind names
  while read -r kind names; do
    # shellcheck disable=SC2086
    printf -- '--enable-%s=%s\n' "${kind}" "$(echo ${names} | tr ' ' ',')"
  done <<EOF
protocol ${PROTOCOLS}
demuxer $(echo ${DEMUXERS})
decoder $(echo ${AUDIO_DECODERS} ${VIDEO_DECODERS})
parser $(echo ${PARSERS})
bsf $(echo ${BITSTREAM_FILTERS})
filter $(echo ${FILTERS})
encoder $(echo ${ENCODERS})
muxer $(echo ${MUXERS})
EOF
}

# The names configure gives the components in config_components.h, one a
# line: CONFIG_MOV_DEMUXER, CONFIG_H264_DECODER, …
component_macros() {
  local kind names name
  while read -r kind names; do
    for name in ${names}; do
      printf 'CONFIG_%s_%s\n' "$(echo "${name}" | tr '[:lower:]' '[:upper:]')" "${kind}"
    done
  done <<EOF
PROTOCOL ${PROTOCOLS}
DEMUXER $(echo ${DEMUXERS})
DECODER $(echo ${AUDIO_DECODERS} ${VIDEO_DECODERS})
PARSER $(echo ${PARSERS})
BSF $(echo ${BITSTREAM_FILTERS})
FILTER $(echo ${FILTERS})
ENCODER $(echo ${ENCODERS})
MUXER $(echo ${MUXERS})
EOF
}
