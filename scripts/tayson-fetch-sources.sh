#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
src="${WB:-$HOME/wisp-build}/src"
logs="${WB:-$HOME/wisp-build}/logs"
mkdir -p "$src" "$logs"
fetch() {
  local name="$1" url="$2" sha="${3:-}"
  if [ ! -s "$src/$name" ]; then
    local urls=("$url") candidate downloaded=0
    case "$url" in
      https://ftp.gnu.org/gnu/*)
        urls+=("https://ftpmirror.gnu.org/gnu/${url#https://ftp.gnu.org/gnu/}" "https://mirrors.kernel.org/gnu/${url#https://ftp.gnu.org/gnu/}")
        ;;
    esac
    for candidate in "${urls[@]}"; do
      echo "Fetching $name from $candidate"
      if curl --fail --location --retry 1 --connect-timeout 20 --max-time 600 -o "$src/$name.part" "$candidate"; then
        downloaded=1
        break
      fi
      rm -f "$src/$name.part"
    done
    if [ "$downloaded" != 1 ]; then echo "All download sources failed: $name" >&2; return 1; fi
    mv "$src/$name.part" "$src/$name"
  fi
  if [ -n "$sha" ]; then
    (cd "$src"; printf '%s  %s\n' "$sha" "$name" | sha256sum -c -)
  else
    local locked
    locked="$(awk -v f="$name" '$2==f{print $1}' "$root/scripts/tayson-sources.sha256")"
    [[ "$locked" =~ ^[0-9a-f]{64}$ ]] || { echo "Missing source digest: $name" >&2; exit 1; }
    (cd "$src"; printf '%s  %s\n' "$locked" "$name" | sha256sum -c -)
  fi
  (cd "$src"; sha256sum "$name") | tee -a "$logs/source-sha256.txt"
}
: > "$logs/source-sha256.txt"
fetch wpewebkit-2.54.2.tar.xz https://wpewebkit.org/releases/wpewebkit-2.54.2.tar.xz f3284e19e47fcb5ac8c63c2e1c113dbd65b2423eb8a545f5b345707829004f56
if [ ! -d "$src/WebKit/.git" ]; then
  temp="$(mktemp -d "$src/webkit.XXXXXX")"
  tar -xf "$src/wpewebkit-2.54.2.tar.xz" -C "$temp" --strip-components=1
  git init -q "$temp"
  git -C "$temp" config user.name "TaySon build"
  git -C "$temp" config user.email "build@localhost"
  git -C "$temp" add -f .
  git -C "$temp" commit -qm "WPE WebKit 2.54.2 release"
  git -C "$temp" am "$root"/patches/webkit/*.patch
  mv "$temp" "$src/WebKit"
fi
git -C "$src/WebKit" log -1 --oneline
echo WEBKIT_SOURCE_READY
fetch icu4c-77_1-src.tgz https://github.com/unicode-org/icu/releases/download/release-77-1/icu4c-77_1-src.tgz
fetch icu-77-1-SHASUM512.txt https://github.com/unicode-org/icu/releases/download/release-77-1/SHASUM512.txt
(cd "$src"; awk '$2=="icu4c-77_1-src.tgz" || $2=="*icu4c-77_1-src.tgz"' icu-77-1-SHASUM512.txt > icu-source.sha512; test -s icu-source.sha512; sha512sum -c icu-source.sha512)
if [ ! -d "$src/icu/source" ]; then tar -xf "$src/icu4c-77_1-src.tgz" -C "$src"; fi
test -f "$src/icu/source/configure"
echo ICU_SOURCE_READY
[ "${1:-}" = "--core-only" ] && exit 0
# Fixed upstream versions matching build-deps.sh. Record digest for subsequent review/pinning.
fetch brotli-1.1.0.tar.gz https://github.com/google/brotli/archive/refs/tags/v1.1.0.tar.gz
fetch expat-2.7.1.tar.xz https://github.com/libexpat/libexpat/releases/download/R_2_7_1/expat-2.7.1.tar.xz
fetch libffi-3.4.8.tar.gz https://github.com/libffi/libffi/releases/download/v3.4.8/libffi-3.4.8.tar.gz
fetch pcre2-10.45.tar.bz2 https://github.com/PCRE2Project/pcre2/releases/download/pcre2-10.45/pcre2-10.45.tar.bz2
fetch glib-2.86.5.tar.xz https://download.gnome.org/sources/glib/2.86/glib-2.86.5.tar.xz
fetch libpsl-0.21.5.tar.gz https://github.com/rockdaboot/libpsl/releases/download/0.21.5/libpsl-0.21.5.tar.gz
fetch nghttp2-1.65.0.tar.xz https://github.com/nghttp2/nghttp2/releases/download/v1.65.0/nghttp2-1.65.0.tar.xz
fetch sqlite-autoconf-3500100.tar.gz https://www.sqlite.org/2025/sqlite-autoconf-3500100.tar.gz
fetch libsoup-3.6.6.tar.xz https://download.gnome.org/sources/libsoup/3.6/libsoup-3.6.6.tar.xz
fetch glib-networking-2.80.1.tar.xz https://download.gnome.org/sources/glib-networking/2.80/glib-networking-2.80.1.tar.xz
fetch libxml2-2.14.4.tar.xz https://download.gnome.org/sources/libxml2/2.14/libxml2-2.14.4.tar.xz
fetch libtasn1-4.21.0.tar.gz https://ftp.gnu.org/gnu/libtasn1/libtasn1-4.21.0.tar.gz
fetch libgpg-error-1.61.tar.bz2 https://www.gnupg.org/ftp/gcrypt/libgpg-error/libgpg-error-1.61.tar.bz2
fetch libgcrypt-1.12.4.tar.bz2 https://www.gnupg.org/ftp/gcrypt/libgcrypt/libgcrypt-1.12.4.tar.bz2
fetch freetype-2.13.3.tar.xz https://download.savannah.gnu.org/releases/freetype/freetype-2.13.3.tar.xz
fetch harfbuzz-11.2.1.tar.xz https://github.com/harfbuzz/harfbuzz/releases/download/11.2.1/harfbuzz-11.2.1.tar.xz
fetch fontconfig-2.16.0.tar.xz https://www.freedesktop.org/software/fontconfig/release/fontconfig-2.16.0.tar.xz
fetch libjpeg-turbo-3.1.0.tar.gz https://github.com/libjpeg-turbo/libjpeg-turbo/releases/download/3.1.0/libjpeg-turbo-3.1.0.tar.gz
fetch libwebp-1.5.0.tar.gz https://storage.googleapis.com/downloads.webmproject.org/releases/webp/libwebp-1.5.0.tar.gz
fetch libxkbcommon-1.10.0.tar.gz https://github.com/xkbcommon/libxkbcommon/archive/refs/tags/xkbcommon-1.10.0.tar.gz
fetch libepoxy-1.5.10.tar.gz https://github.com/anholt/libepoxy/archive/refs/tags/1.5.10.tar.gz
echo DEPENDENCY_ARCHIVES_READY
