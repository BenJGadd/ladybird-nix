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
