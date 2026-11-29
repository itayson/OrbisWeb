#!/usr/bin/env bash
# Build from a provisioned PS4 toolchain. No silent feature downgrades.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
kit="$HOME/ps4-kit"
wb="$HOME/wisp-build"
psb="$HOME/ps4kit-build"
sdk="${OPENORBIS:-/opt/pacbrew/ps4/openorbis}"
version="${WISP_VERSION:-01.01}"
missing=0
require_file() { if [ ! -s "$1" ]; then echo "MISSING $1"; missing=1; fi; }
require_dir() { if [ ! -d "$1" ]; then echo "MISSING $1"; missing=1; fi; }
for t in clang-21 clang++-21 ld.lld-21 llvm-ar-21 cmake ninja git python3; do
  if ! command -v "$t" >/dev/null; then echo "MISSING tool $t"; missing=1; fi
done
require_file "$kit/toolchain/env.sh"
require_file "$sdk/lib/crt1.o"
require_file "$psb/sysroot/lib/libc++.a"
require_file "$wb/host/bin/ps4-pkg-config"
require_file "$wb/sysroot/lib/libglib-2.0.a"
require_file "$wb/build/mesa/src/amd/vulkan/libvulkan_radeon.a"
require_file "$wb/build/webkit-wasm/libwisp-webkit.a"
require_file "$wb/build/webkit-jit/libwisp-webkit.a"
require_file "$wb/build/dawn/src/dawn/native/libwebgpu_dawn.a"
require_file "$wb/media/lib/libgstreamer-full-1.0.a"
require_file "$wb/aria2/lib/libaria2.a"
require_file "$wb/archive/lib/libarchive.a"
require_file "$wb/fonts/noto/NotoNaskhArabic-Regular.ttf"
require_file "$wb/fonts/noto/NotoSansCJK-Regular.ttc"
require_dir "$wb/src/WebKit"
require_dir "$wb/src/mesa"
require_dir "$wb/src/dawn"
if [ "$missing" -ne 0 ]; then
    echo "PS4 build prerequisites absent; no PKG generated." >&2
    exit 1
fi
if [ "${1:-}" = "--check" ]; then echo "PS4 build preflight passed"; exit 0; fi
if [[ ! "$version" =~ ^[0-9]{2}\.[0-9]{2}$ ]]; then echo "Invalid version" >&2; exit 2; fi
if [ -e "$HOME/wisp" ] || [ -L "$HOME/wisp" ]; then
    [ "$(realpath "$HOME/wisp")" = "$root" ] || { echo "Existing ~/wisp points to another checkout"; exit 1; }
else
    ln -s "$root" "$HOME/wisp"
fi
export WISP="$root" WB="$wb" WISP_VERSION="$version" WISP_WITH_UNRAR=0
export WISP_JOBS="${WISP_JOBS:-2}"
bash "$root/app/build.sh" clean
pkg="$root/out/OrbisWeb-v$version.pkg"
test -s "$pkg"
# PS4 PKG magic is 0x7f434e54.
python3 - "$pkg" <<'PY'
import sys
with open(sys.argv[1], "rb") as f:
    if f.read(4) != b"\x7fCNT":
        raise SystemExit("Unexpected PS4 PKG header")
PY
(cd "$root/out" && sha256sum "OrbisWeb-v$version.pkg" > "OrbisWeb-v$version.pkg.sha256")
echo "PKG built: $pkg"
