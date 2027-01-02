# Runs before the AppImage starts (package.nix sources it).
#
# Ladybird's bundled FFmpeg (libavcodec-ladybird.so) is built without the H.264 and H.265
# decoders, so those videos need a system libavcodec. Ladybird looks for one on the dynamic
# loader's search path (libavcodec.so.60 to 63; Debian's ladybird package Recommends it),
# which NixOS doesn't provide, so H.264/H.265 video didn't play at all in this package.
# Point Ladybird at nixpkgs' FFmpeg instead, using LADYBIRD_SYSTEM_FFMPEG_LIBAVCODEC, the
# variable upstream provides for a libavcodec in a non-standard place. Ladybird loads it
# before its media processes sandbox themselves. A value already set in the environment wins.
#
# package.nix fills in the FFmpeg library path. The newest supported major is tried first;
# keep this range in sync with LOWEST/HIGHEST_VERIFIED_LIBAVCODEC_MAJOR in upstream's
# Libraries/LibMediaCodecs/FFmpeg/FFmpegFunctions.h when updating sources.json. If nixpkgs'
# FFmpeg moves past that range, no variable is set, H.264/H.265 stop playing, and the VM
# test in tests/vm.nix fails instead of the weekly nixpkgs update going through.

if [ -z "${LADYBIRD_SYSTEM_FFMPEG_LIBAVCODEC:-}" ]; then
  for major in 63 62 61 60; do
    libavcodec=@ffmpegLib@/lib/libavcodec.so.$major
    if [ -e "$libavcodec" ]; then
      export LADYBIRD_SYSTEM_FFMPEG_LIBAVCODEC="$libavcodec"
      break
    fi
  done
  unset libavcodec major
fi
