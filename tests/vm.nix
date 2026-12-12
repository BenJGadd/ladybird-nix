# The check every release has to pass: a NixOS VM with Mesa's software drivers, which NixOS
# sets up the same way as a real GPU's. Ladybird's sandbox is on.
{ pkgs, ladybird }:
let
  check = pkgs.writeText "pixels.py" ''
    import sys
    from PIL import Image

    image = Image.open(sys.argv[1]).convert("RGB")
    for name, point, expected in [
        ("WebGL canvas", (100, 60), (0, 204, 0)),
        ("page", (100, 450), (0, 0, 204)),
    ]:
        got = image.getpixel(point)
        ok = all(abs(a - b) <= 8 for a, b in zip(got, expected))
        print(f"{name}: {got} {'ok' if ok else 'WRONG, expected ' + str(expected)}")
        if not ok:
            sys.exit(1)
  '';

  # A decoded video frame is solid green in the middle of the 320x240 video, and the blue
  # page shows below it. YUV conversion shifts the green, so only require green-dominant.
  videoCheck = pkgs.writeText "video-pixels.py" ''
    import sys
    from PIL import Image

    image = Image.open(sys.argv[1]).convert("RGB")
    r, g, b = image.getpixel((160, 120))
    print(f"video: {(r, g, b)}")
    if not (g > 80 and r < 40 and b < 40):
        sys.exit(1)
    got = image.getpixel((10, 250))
    ok = all(abs(a - c) <= 8 for a, c in zip(got, (0, 0, 204)))
    print(f"page: {got} {'ok' if ok else 'WRONG, expected (0, 0, 204)'}")
    if not ok:
        sys.exit(1)
  '';

  mkVideoPage = src: pkgs.writeText "video-${src}.html" ''
    <!doctype html>
    <body style="margin:0;background:#0000cc">
    <video autoplay muted loop playsinline width=320 height=240 src="${src}"></video>
    <script>document.querySelector("video").play().catch(() => {});</script>
    </body>
  '';

  # vp9 is decoded by the FFmpeg bundled in the AppImage. h264 is not in it, so it needs
  # the system libavcodec that ffmpeg-env.sh points Ladybird at.
  videos = pkgs.runCommand "ladybird-video-probes" { nativeBuildInputs = [ pkgs.ffmpeg ]; } ''
    mkdir -p $out
    ffmpeg -y -v error -f lavfi -i color=c=green:s=320x240:d=3:r=25 -c:v libvpx-vp9 -b:v 200k $out/vp9.webm
    ffmpeg -y -v error -f lavfi -i color=c=green:s=320x240:d=3:r=25 -c:v libx264 -pix_fmt yuv420p $out/h264.mp4
    cp ${mkVideoPage "vp9.webm"} $out/vp9.html
    cp ${mkVideoPage "h264.mp4"} $out/h264.html
  '';
in
pkgs.testers.runNixOSTest {
  name = "ladybird";

  nodes.machine =
    { pkgs, ... }:
    {
      hardware.graphics.enable = true;
      fonts.packages = [ pkgs.dejavu_fonts ];
      environment.systemPackages = [
        ladybird
        (pkgs.python3.withPackages (p: [ p.pillow ]))
      ];
      # There's no display in the VM, so Qt draws to memory.
      environment.variables.QT_QPA_PLATFORM = "offscreen";
      virtualisation.memorySize = 4096;
      virtualisation.cores = 2;
    };

  testScript = ''
    page = "file://${../tests/webgl.html}"
    shoot = "Ladybird --headless=screenshot --screenshot-delay 5 --temporary-profile"

    machine.wait_for_unit("multi-user.target")

    version = machine.succeed("Ladybird --version").strip()
    assert "${ladybird.version}" in version, version

    # The sandbox stays on in every run below.
    output = machine.succeed(f"{shoot} --screenshot-path /tmp/with.png {page} 2>&1")
    assert "vkCreateInstance returned" not in output, output[-3000:]
    status, pixels = machine.execute("python3 ${check} /tmp/with.png")
    assert status == 0, pixels + output[-3000:]
    print(pixels)
    machine.copy_from_machine("/tmp/with.png")

    # Video playback, with the sandbox on: vp9 comes from Ladybird's bundled FFmpeg, h264
    # from the system libavcodec ffmpeg-env.sh selects. A green centre pixel means a frame
    # was actually decoded and presented.
    for name in ["vp9", "h264"]:
        output = machine.succeed(
            f"Ladybird --headless=screenshot --screenshot-delay 10 --temporary-profile"
            f" --screenshot-path /tmp/{name}.png file://${videos}/{name}.html 2>&1"
        )
        status, pixels = machine.execute(f"python3 ${videoCheck} /tmp/{name}.png")
        assert status == 0, name + ": " + pixels + output[-3000:]
        print(name + ": " + pixels)

    # Run it again without nixos-gpu-env.sh. That should fail. If it passes, upstream has fixed
    # issue #15448 and the script can go.
    bare = "${ladybird}/bin/.ladybird-wrapped"
    machine.execute(f"{bare} --headless=screenshot --screenshot-delay 5 --temporary-profile --screenshot-path /tmp/without.png {page} > /tmp/without.log 2>&1")
    status, _ = machine.execute("python3 ${check} /tmp/without.png")
    if status == 0:
        print("SHIM NO LONGER NEEDED: WebGL works without nixos-gpu-env.sh")
    else:
        print("shim still needed, as expected")
  '';
}
