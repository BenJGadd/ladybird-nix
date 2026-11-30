# Ladybird's official AppImage, run as it is inside nixpkgs' AppImage environment, with the
# launcher script (nixos-gpu-env.sh) added. sources.json says which release.
{
  lib,
  appimageTools,
  fetchurl,
  coreutils,
  libglvnd,
  makeWrapper,
  replaceVars,
}:
let
  source = lib.importJSON ./sources.json;
  inherit (source) version;

  src = fetchurl { inherit (source) url sha256; };

  # Only used for the desktop entry and the icon.
  extracted = appimageTools.extract {
    pname = "ladybird";
    inherit version src;
  };

  launcherEnv = replaceVars ./nixos-gpu-env.sh { inherit coreutils libglvnd; };
in
appimageTools.wrapType2 {
  pname = "ladybird";
  inherit version src;

  nativeBuildInputs = [ makeWrapper ];

  extraInstallCommands = ''
    # The desktop entry starts `Ladybird`, so provide that name too.
    ln -s ladybird $out/bin/Ladybird

    wrapProgram $out/bin/ladybird --run ". ${launcherEnv}"

    install -Dm444 ${extracted}/org.ladybird.Ladybird.desktop -t $out/share/applications
    install -Dm444 ${extracted}/usr/share/icons/hicolor/scalable/apps/org.ladybird.Ladybird.svg \
      -t $out/share/icons/hicolor/scalable/apps
  '';

  meta = {
    description = "Independent web browser with its own engine (unofficial package of the upstream release)";
    homepage = "https://ladybird.org";
    license = lib.licenses.bsd2;
    mainProgram = "Ladybird";
    platforms = [ "x86_64-linux" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
