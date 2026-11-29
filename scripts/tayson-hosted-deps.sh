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
# No host lib substitutions: inventory the actual target sysroot.
for l in libz.a libpng.a libssl.a libcrypto.a; do
  if [ ! -s "$PSB/sysroot/lib/$l" ]; then
    echo "Target library missing: $PSB/sysroot/lib/$l" >&2
    exit 1
  fi
done
bash "$root/scripts/build-deps.sh" 2>&1 | tee "$WB/logs/hosted-build-deps.log"
echo WISP_DEPENDENCIES_BUILT
