#!/usr/bin/env bash
# Run after successful tayson-bootstrap-sdk.sh on the same ephemeral runner.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export WISP="$root" WB="$HOME/wisp-build" PSB="$HOME/ps4kit-build"
export OPENORBIS=/opt/pacbrew/ps4/openorbis
export WISP_JOBS="${WISP_JOBS:-2}" JOBS="${JOBS:-2}"
mkdir -p "$WB/logs" "$PSB/src"
bash "$root/scripts/tayson-fetch-sources.sh"
# Mesa headers are required even before the Wisp-specific EGL/Zink build.
# Use the original kit's pinned patch series; do not guess the missing Etterna commits.
mesa="$PSB/src/mesa"
if [ ! -d "$mesa/.git" ]; then
  git init -q "$mesa"
  git -C "$mesa" remote add origin https://gitlab.freedesktop.org/mesa/mesa.git
  git -C "$mesa" fetch --depth=1 origin refs/tags/mesa-26.0.8
  git -C "$mesa" checkout -b ps4-kit FETCH_HEAD
  git -C "$mesa" -c user.name='TaySon build' -c user.email=build@localhost am "$HOME"/ps4-kit/gpu/mesa-patches/*.patch
fi
git -C "$mesa" rev-parse HEAD | tee "$WB/logs/mesa-base.txt"
for d in EGL KHR GLES2 GLES3 GL; do test -d "$mesa/include/$d"; done
echo MESA_BASE_HEADERS_READY
python3 -m venv "$PSB/mesa-venv"
"$PSB/mesa-venv/bin/pip" install 'meson==1.9.2' 'mako==1.3.10' 'PyYAML==6.0.2' 'packaging==25.0'
# Build TLS for the PS4 target; the historical PacBrew portlibs contain no OpenSSL.
source "$root/scripts/env.sh"
if [ ! -s "$PS4_SYSROOT/lib/libssl.a" ] || [ ! -s "$PS4_SYSROOT/lib/libcrypto.a" ]; then
  sslver=3.5.0
  sslarchive="$WB/src/openssl-$sslver.tar.gz"
  curl --fail --location --retry 3 -o "$sslarchive.part" "https://github.com/openssl/openssl/releases/download/openssl-$sslver/openssl-$sslver.tar.gz"
  mv "$sslarchive.part" "$sslarchive"
  # Same OpenSSL source and digest as upstream scripts/build-aria2.sh.
  printf '%s  %s\n' 344d0a79f1a9b08029b0744e2cc401a43f9c90acd1044d09a530b4885a8e9fc0 "$sslarchive" | sha256sum -c -
  sslbuild="$WB/build/openssl-ps4"
  mkdir -p "$sslbuild"
  tar -xf "$sslarchive" -C "$sslbuild" --strip-components=1
  # OpenOrbis uses musl's POSIX strerror_r ABI even when _GNU_SOURCE is defined.
  python3 - "$sslbuild/crypto/o_str.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()
old = "#elif defined(_GNU_SOURCE)\n    char *err;"
new = "#elif defined(__PS4__)\n    return buflen != 0 && strerror_r(errnum, buf, buflen) == 0;\n#elif defined(_GNU_SOURCE)\n    char *err;"
if s.count(old) != 1:
    raise SystemExit("Unexpected OpenSSL strerror_r source")
p.write_text(s.replace(old, new, 1))
PY
  (
    cd "$sslbuild"
    env -u CPPFLAGS -u LDFLAGS -u LIBS CC="clang-$CLANG_VER" AR="llvm-ar-$CLANG_VER" RANLIB="llvm-ranlib-$CLANG_VER" CFLAGS="$WISP_CFLAGS" \
      perl Configure BSD-x86_64 no-shared no-module no-dso no-async no-tests no-docs no-devcryptoeng \
      --prefix="$PS4_SYSROOT" --libdir=lib --openssldir=/data/Wisp/ssl
    make -j"$WISP_JOBS" build_libs
    make install_dev
  ) 2>&1 | tee "$WB/logs/openssl-ps4.log"
fi
# No host lib substitutions: inventory the actual target sysroot.
for l in libz.a libpng.a libssl.a libcrypto.a; do
  if [ ! -s "$PSB/sysroot/lib/$l" ]; then
    echo "Target library missing: $PSB/sysroot/lib/$l" >&2
    exit 1
  fi
done
bash "$root/scripts/build-deps.sh" 2>&1 | tee "$WB/logs/hosted-build-deps.log"
echo WISP_DEPENDENCIES_BUILT
