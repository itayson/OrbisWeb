#!/usr/bin/env bash
# Experimental SDK provisioning for an ephemeral Linux runner.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export PSB="$HOME/ps4kit-build"
export OPENORBIS=/opt/pacbrew/ps4/openorbis
export PS4_SYSROOT="$PSB/sysroot"
export CLANG_VER=21 JOBS="${JOBS:-2}"
export PATH="$PSB/host-tools/bin:$PATH"
base=a4f7bfb54a08f6a217cc7129800b60078052e3ad
url=https://github.com/PacBrew/pacbrew-packages/releases/download/1.0.0/pacbrew-ps4-openorbis-1.0.0.tar.xz
mkdir -p "$PSB"/{src,build,logs,host-tools/bin,sysroot}
if [ ! -d "$HOME/ps4-kit/.git" ]; then
  git init -q "$HOME/ps4-kit"
  git -C "$HOME/ps4-kit" remote add origin https://github.com/iHaiDeeZ/ps4-kit.git
  git -C "$HOME/ps4-kit" fetch --depth=1 origin "$base"
  git -C "$HOME/ps4-kit" checkout --detach FETCH_HEAD
  git -C "$HOME/ps4-kit" apply --check "$root/patches/ps4-kit/ps4-kit-wisp.patch"
  git -C "$HOME/ps4-kit" apply "$root/patches/ps4-kit/ps4-kit-wisp.patch"
fi
test "$(git -C "$HOME/ps4-kit" rev-parse HEAD)" = "$base"
echo "PS4_KIT_BASE=$base"
if [ ! -s "$OPENORBIS/lib/crt1.o" ]; then
  archive="$PSB/src/pacbrew-ps4-openorbis-1.0.0.tar.xz"
  curl --fail --location --retry 3 --output "$archive.part" "$url"
  mv "$archive.part" "$archive"
  sha256sum "$archive" | tee "$PSB/logs/pacbrew-sha256.txt"
  # Digest observed in CI run 46264054441 from the fixed upstream release URL.
  # This is a content pin, not independent signature verification.
  printf '%s  %s\n' 38ab724d12a681fa905a0e917041432210da83c8c1e59ecb8415b382afd38954 "$archive" | sha256sum -c -
  # Extract into a temporary unprivileged directory and locate the SDK from its crt1.o.
  stage="$(mktemp -d)"
  tar -xJf "$archive" -C "$stage" --no-same-owner --no-same-permissions
  crt="$(find "$stage" -path '*/openorbis/lib/crt1.o' -print -quit)"
  test -n "$crt"
  sdk="${crt%/lib/crt1.o}"
  sudo mkdir -p /opt/pacbrew/ps4
  sudo cp -a "$sdk" /opt/pacbrew/ps4/
  # Preserve adjacent portlibs if the snapshot includes them.
  if [ -d "$(dirname "$sdk")/portlibs" ]; then
    sudo cp -a "$(dirname "$sdk")/portlibs" /opt/pacbrew/ps4/
  fi
  rm -rf "$stage"
fi
test -s "$OPENORBIS/lib/crt1.o"
test -s "$OPENORBIS/link.x"
echo "SDK_READY"
# Copy only available target libraries and headers into the cross sysroot, never host libraries.
for prefix in /opt/pacbrew/ps4/portlibs "$OPENORBIS/usr"; do
  [ -d "$prefix" ] || continue
  for d in include lib share; do
    [ ! -d "$prefix/$d" ] || cp -a "$prefix/$d" "$PS4_SYSROOT/"
  done
done
# Build the exact libc++ version used upstream instead of substituting the host C++ library.
chmod +x "$HOME/ps4-kit/toolchain/prepare-sysroot.sh" "$HOME/ps4-kit/toolchain/ucontext-overlay.sh"
bash "$HOME/ps4-kit/toolchain/build-libcxx.sh" 2>&1 | tee "$PSB/logs/libcxx.log"
test -s "$PS4_SYSROOT/lib/libc++.a"
test -s "$PS4_SYSROOT/lib/libc++abi.a"
echo "LIBCXX_READY"
# Supply an explicit object instead of relying on archive lookup order.
obj="$PS4_SYSROOT/lib/ps4-inet-aton.o"
clang-21 --target=x86_64-pc-freebsd12-elf -D_GNU_SOURCE -D__PS4__ -nostdlibinc -isystem "$PS4_SYSROOT/libc-overlay" -isystem "$OPENORBIS/include" -fPIC -O2 -c "$root/scripts/compat/ps4-inet-aton.c" -o "$obj"
llvm-nm-21 --defined-only "$obj" | tee "$PSB/logs/inet-aton-symbols.txt"
bash "$root/scripts/setup-tree.sh"
# Exercise the actual SDK link, including musl's internal IPv4 lookup path.
source "$root/scripts/env.sh"
cat > "$PSB/build/inet-aton-probe.c" <<'EOF'
#include <netdb.h>
int main(void) {
    struct addrinfo *result = 0;
    int rc = getaddrinfo("127.0.0.1", "80", 0, &result);
    if (result) freeaddrinfo(result);
    return rc;
}
EOF
# These are the same flags used by setup-tree.sh for dependency links.
clang-21 $WISP_CFLAGS "$PSB/build/inet-aton-probe.c" $WISP_LINK_PRE -Wl,--start-group $WISP_LINK_POST -Wl,--end-group -o "$PSB/build/inet-aton-probe.elf" 2>&1 | tee "$PSB/logs/inet-aton-link.log"
test -s "$PSB/build/inet-aton-probe.elf"
echo "PS4_INET_ATON_LINK_READY"
echo "WISP_CROSS_READY"
