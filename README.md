<div align="center">

<br>
<p>
  <img src="https://ladybird.org/assets/img/avatar-black-purple.png" height="64" alt="Ladybird">
  <img src="assets/plus.svg" height="64" alt="+">
  <img src="https://raw.githubusercontent.com/NixOS/nixos-artwork/master/logo/nix-snowflake-colours.svg" height="64" alt="Nix">
</p>

# ladybird-nix

A Nix package that runs Ladybird's official prebuilt AppImage with GPU support on NixOS.

<p>
  <a href="https://github.com/LadybirdBrowser/ladybird/releases/latest"><img src="https://img.shields.io/github/v/release/LadybirdBrowser/ladybird?display_name=tag&amp;label=Ladybird&amp;style=flat-square&amp;labelColor=2F353D&amp;color=6B4FBB" alt="Latest Ladybird release"></a>&nbsp;
  <a href="https://github.com/BenJGadd/ladybird-nix?tab=MIT-1-ov-file"><img src="https://img.shields.io/badge/license-MIT-1A1E24?style=flat-square&amp;labelColor=2F353D" alt="MIT"></a>&nbsp;
  <img src="https://img.shields.io/badge/platform-x86__64--linux-1A1E24?style=flat-square&amp;labelColor=2F353D" alt="x86_64 Linux">&nbsp;
  <a href="https://ladybird.org/download/#linux-appimage"><img src="https://img.shields.io/badge/binary-official%20release-1A1E24?style=flat-square&amp;labelColor=2F353D" alt="Official release"></a>
</p>

</div>

## Use

```sh
nix run github:BenJGadd/ladybird-nix
```

As a flake input, on NixOS:

```nix
{
  inputs.ladybird.url = "github:BenJGadd/ladybird-nix";
  inputs.ladybird.inputs.nixpkgs.follows = "nixpkgs"; # optional

  # in a nixosSystem's modules:
  #   ladybird.nixosModules.default   (makes pkgs.ladybird this package)
  #   { programs.ladybird.enable = true; }
}
```

Or take only the package: `ladybird.packages.x86_64-linux.default`, or the overlay
`ladybird.overlays.default`. Update with `nix flake update ladybird`.

## Overview

The flake downloads Ladybird's official AppImage and runs it as it is, inside nixpkgs' AppImage
environment, without recompiling or patching.

`update.sh` writes `sources.json`. It holds the pinned release copied from
[Ladybird's release list](https://download.ladybird.org/releases.json).

`tests/vm.nix` must pass for every new release. It boots a NixOS VM and confirms the
version, that a page renders, that Vulkan and WebGL work, and that VP9 and H.264 video
play, all with Ladybird's sandbox on.

`.github/workflows/update.yml` runs `update.sh` every ten minutes. For a new release it runs that
check and, if it passes, commits the release and tags it with the Ladybird version.

### The launcher scripts

Ladybird's GPU sandbox can't see the graphics drivers on NixOS. It assumes drivers are located in
`/usr` and doesn't look in `/nix/store`. Without the launcher script, Vulkan fails and WebGL
doesn't work ([upstream issue 15448](https://github.com/LadybirdBrowser/ladybird/issues/15448)).

`nixos-gpu-env.sh` runs just before the browser starts and points Ladybird at the NixOS driver
paths with three compatible sandbox variables: `VK_DRIVER_FILES`,
`__EGL_VENDOR_LIBRARY_FILENAMES` and `__EGL_VENDOR_LIBRARY_DIRS`. (It also clears the Qt
plugin variables, which break the Qt bundled in the AppImage.)

The test also checks whether WebGL runs without the script. When the upstream bug is fixed, the
script will be dropped.

Video is similar. The FFmpeg bundled in the AppImage (`libavcodec-ladybird.so`) is built without
the H.264 and H.265 decoders, so Ladybird loads a system `libavcodec` for them — upstream
expects one on the loader's search path, as Debian's ladybird package recommends. NixOS has
none there, so H.264/H.265 video (VP9, AV1 and the other bundled codecs played fine) didn't
play at all. `ffmpeg-env.sh` sets `LADYBIRD_SYSTEM_FFMPEG_LIBAVCODEC`, upstream's variable
for a libavcodec in a non-standard place, to nixpkgs' FFmpeg library. Ladybird only accepts
libavcodec majors 60 to 63, so the script picks the newest of those that nixpkgs provides;
if a future FFmpeg moves past them, H.264/H.265 stop and the VM test fails (which also
blocks the weekly nixpkgs update in CI) rather than silently regressing.

Tested on an NVIDIA GPU and Mesa's software drivers (VM test).

## License

The packaging is MIT. Ladybird is BSD-2-Clause.

Ladybird's own binary, packaged by [BenJGadd](https://github.com/BenJGadd); not an official Ladybird package.

Ladybird and its logo are trademarks of the Ladybird Browser Initiative
([policy](https://ladybird.org/trademark/)). The Nix snowflake is from
[nixos-artwork](https://github.com/NixOS/nixos-artwork), CC BY 4.0.
