# Runs before the AppImage starts (package.nix sources it).
#
# On NixOS, Ladybird's GPU sandbox blocks the graphics drivers. It expects them under /usr,
# but NixOS keeps them in /nix/store, behind symlinks in /run/opengl-driver. Vulkan then fails
# and WebGL has no context (https://github.com/LadybirdBrowser/ladybird/issues/15448).
#
# The sandbox already allows the paths named by the standard driver variables, so this sets
# them to the real store paths. Nothing in Ladybird is patched.
#
# Delete this file when tests/vm.nix prints "SHIM NO LONGER NEEDED".
# package.nix fills in the coreutils and libglvnd paths.

drivers=/run/opengl-driver
if [ -d "$drivers" ]; then
  # Join the arguments with colons.
  __lb_join() { local IFS=:; echo "$*"; }

  # The manifests are symlinks. The sandbox checks the file they point to, so use the real path.
  __lb_resolve() {
    local f
    for f in "$@"; do
      [ -e "$f" ] && @coreutils@/bin/readlink -f "$f"
    done
  }

  mapfile -t __lb_icds < <(__lb_resolve "$drivers"/share/vulkan/icd.d/*.json)
  mapfile -t __lb_egls < <(__lb_resolve "$drivers"/share/glvnd/egl_vendor.d/*.json)

  [ "${#__lb_icds[@]}" -gt 0 ] && export VK_DRIVER_FILES="$(__lb_join "${__lb_icds[@]}")"

  if [ "${#__lb_egls[@]}" -gt 0 ]; then
    export __EGL_VENDOR_LIBRARY_FILENAMES="$(__lb_join "${__lb_egls[@]}")"
    # The drivers load their libraries from their own store paths. glvnd ignores this variable
    # while FILENAMES is set, so it only lets the sandbox read these paths. If nix-store isn't
    # available, allow all of /nix/store instead.
    __lb_closure=$(nix-store -qR "$(@coreutils@/bin/readlink -f "$drivers")" 2>/dev/null) || __lb_closure=/nix/store
    # The AppImage environment's own libEGL.so.1 (glvnd) is opened after the sandbox starts, so
    # it needs allowing too. Mesa's closure doesn't include it.
    __lb_closure="$__lb_closure @libglvnd@"
    # shellcheck disable=SC2086 # one word per store path
    export __EGL_VENDOR_LIBRARY_DIRS="$(__lb_join $__lb_closure)"
    unset __lb_closure
  fi

  unset -f __lb_join __lb_resolve
  unset __lb_icds __lb_egls
fi
unset drivers

# NixOS exports Qt plugin paths in every shell. They make the AppImage load the system's Qt
# plugins against its own Qt, which fails.
unset QT_PLUGIN_PATH QML2_IMPORT_PATH QML_IMPORT_PATH QT_QPA_PLATFORM_PLUGIN_PATH
