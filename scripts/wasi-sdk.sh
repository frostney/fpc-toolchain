#!/usr/bin/env bash
# wasi-sdk.sh — wasm-ld and a wasm32-wasip1 sysroot from wasi-sdk's prebuilt release (sha256-pinned), so that
# wasm32-wasip1 programs link C libraries through FPC's external linker (-Xe). A version ships them when its
# toolchain.conf names the target in WASI_SDK_TARGETS.
#
#   scripts/wasi-sdk.sh ld HOST OUT     wasm-ld that runs on HOST (x86_64-linux, aarch64-linux, aarch64-darwin,
#                                       x86_64-darwin, x86_64-win64, aarch64-win64) in OUT/bin, the LLVM libraries
#                                       it loads in OUT/lib (Linux, macOS), licences in OUT/share/wasi-sdk
#   scripts/wasi-sdk.sh sysroot OUT     OUT/wasi-sysroot: lib/wasm32-wasip1 with wasi-libc (and its emulation
#                                       libraries) and compiler-rt's builtins (libclang_rt.builtins.a), libc++
#                                       and libc++abi in noeh/ and eh/ (without and with wasm exceptions),
#                                       libunwind in eh/, and licences; no headers, no LTO or shared variants:
#                                       FPC links these archives, it does not compile C
#
# The downloads go to WASI_SDK_CACHE (default OUT/.download) and are checked against the pins below. The
# build's archives carry OUT/bin, OUT/lib and OUT/share as cross/bin, cross/lib and cross/share, and the sysroot in
# the wasm32-wasip1 units archive (units/wasm32-wasip1/wasi-sysroot), where the installers' fpc.cfg finds it (-Fl).
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
WASI_SDK_VERSION=34.0
WASI_SDK_TAG=wasi-sdk-34
WASI_SDK_URL=https://github.com/WebAssembly/wasi-sdk/releases/download/$WASI_SDK_TAG
# sha256 of each release asset (the digests GitHub lists for the release)
pin() {
  case $1 in
    wasi-sdk-34.0-x86_64-linux.tar.gz) echo b761e3a0721dbae9c09a0059e5fdb2bf917d1b4a8a7b430fb3b5aafb0984b2c4 ;;
    wasi-sdk-34.0-arm64-linux.tar.gz) echo f7e243dff54d60bcc576e94d6166b69f410f2500ae4a9ceef34315be10e77971 ;;
    wasi-sdk-34.0-arm64-macos.tar.gz) echo 9c59398106b417f8f14913380fdf0097a8cc0ff4af9eb3ce0065a859e88d49e9 ;;
    wasi-sdk-34.0-x86_64-macos.tar.gz) echo 87d27fa8adc68dee59bfbf2e22a6d34ef717c34d6bf1d8af2a56fc929d9ce0eb ;;
    wasi-sdk-34.0-x86_64-windows.tar.gz) echo cccb5c323a9b34f0349a9b09e8804a0a7632c68c3310f4b5f437ed57d7e71d8f ;;
    wasi-sdk-34.0-arm64-windows.tar.gz) echo 45e1c71f3e965621e7b98ebe1d37b0e4b1f77f3e8072113ffb4534e67b1a4b7c ;;
    wasi-sysroot-34.0.tar.gz) echo 9d813544eeebe38b7b8f2244ed591de46b6db812c6dd1a257ff9f0d2a905a2be ;;
    libclang_rt-34.0.tar.gz) echo eee3e634dcf71aa22b1333391623cf5c9965a637dc428a27b1a858c026c587f1 ;;
    *) echo "wasi-sdk.sh: no pin for $1" >&2; return 1 ;;
  esac
}
usage() { sed -n '2,18p' "$0" >&2; exit 2; }
mode=${1:-}; [ "$mode" = ld ] || [ "$mode" = sysroot ] || usage
if [ "$mode" = ld ]; then host=${2:-}; out=${3:-}; else host=; out=${2:-}; fi
[ -n "$out" ] || usage
mkdir -p "$out"; out=$(cd "$out" && pwd)
cache=${WASI_SDK_CACHE:-$out/.download}; mkdir -p "$cache"
lic=$here/licenses/wasi-sdk

sha256() { (sha256sum "$1" 2>/dev/null || shasum -a 256 "$1") | cut -d' ' -f1; }
fetch() { # fetch ASSET -> $cache/ASSET, checked against its pin
  local f=$cache/$1 want; want=$(pin "$1")
  if [ ! -s "$f" ] || [ "$(sha256 "$f")" != "$want" ]; then
    curl -fsSL --connect-timeout 20 --retry 3 --retry-all-errors -o "$f.part" "$WASI_SDK_URL/$1"
    mv "$f.part" "$f"
  fi
  [ "$(sha256 "$f")" = "$want" ] || { echo "wasi-sdk.sh: sha256 mismatch for $1" >&2; rm -f "$f"; exit 1; }
}
# GNU tar takes member patterns only with --wildcards; bsdtar (macOS) always does
wild=; tar --version 2>/dev/null | grep -q 'GNU tar' && wild=--wildcards
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT

if [ "$mode" = ld ]; then
  case $host in
    x86_64-linux) sdk=x86_64-linux ;; aarch64-linux) sdk=arm64-linux ;;
    aarch64-darwin) sdk=arm64-macos ;; x86_64-darwin) sdk=x86_64-macos ;;
    # wasi-sdk 34's arm64-windows tools are x64 builds: Windows 11 on Arm runs them under emulation
    x86_64-win64) sdk=x86_64-windows ;; aarch64-win64) sdk=arm64-windows ;;
    *) echo "wasi-sdk.sh: no wasi-sdk build for host $host" >&2; exit 1 ;;
  esac
  a=wasi-sdk-$WASI_SDK_VERSION-$sdk.tar.gz; fetch "$a"
  top=wasi-sdk-$WASI_SDK_VERSION-$sdk
  mkdir -p "$out/bin" "$out/share/wasi-sdk/licenses"
  case $host in
    *-win64)
      # a static build that needs only the Microsoft Visual C++ runtime, as all of wasi-sdk's Windows tools do
      tar -xzf "$cache/$a" -C "$work" "$top/bin/wasm-ld.exe" "$top/VERSION"
      cp "$work/$top/bin/wasm-ld.exe" "$out/bin/wasm-ld.exe" ;;
    *)
      # lld picks its flavour from the name it runs under; it loads libLLVM, and libLLVM libedit where wasi-sdk
      # built it, from ../lib (rpath $ORIGIN/../lib, @loader_path/../lib)
      # libLLVM loads libedit where wasi-sdk built it, which is everywhere but x86_64 macOS
      if [ "$host" = x86_64-darwin ]; then
        tar -xzf "$cache/$a" -C "$work" $wild "$top/bin/lld" "$top/VERSION" "$top/lib/libLLVM*"
      else
        tar -xzf "$cache/$a" -C "$work" $wild "$top/bin/lld" "$top/VERSION" "$top/lib/libLLVM*" "$top/lib/libedit*"
      fi
      mkdir -p "$out/lib"
      cp "$work/$top/bin/lld" "$out/bin/wasm-ld"
      case $host in
        *-linux) libs="libLLVM.so.23.1-wasi-sdk libedit.so.0" ;;
        *-darwin) libs="libLLVM.23.1-wasi-sdk.dylib libedit.0.dylib" ;;
      esac
      [ "$host" = x86_64-darwin ] && libs=${libs% libedit*}
      for l in $libs; do
        [ -e "$work/$top/lib/$l" ] || { echo "wasi-sdk.sh: $a has no lib/$l" >&2; exit 1; }
        cp -L "$work/$top/lib/$l" "$out/lib/$l"
      done
      if [ -e "$out/lib/libedit.so.0" ] || [ -e "$out/lib/libedit.0.dylib" ]; then
        cp "$lic/libedit.txt" "$out/share/wasi-sdk/licenses/"
      fi ;;
  esac
  cp "$work/$top/VERSION" "$out/share/wasi-sdk/VERSION"
  cp "$lic/llvm.txt" "$lic/llvm-third-party.txt" "$lic/lld.txt" "$out/share/wasi-sdk/licenses/"
  # where the tool runs here, prove that it loads its libraries
  me=$(uname -m | sed 's/arm64/aarch64/; s/amd64/x86_64/')-$(uname -s | tr '[:upper:]' '[:lower:]')
  if [ "$me" = "$host" ]; then "$out/bin/wasm-ld" --version; fi
  echo "wasm-ld for $host: $(cd "$out" && find bin lib -type f 2>/dev/null | tr '\n' ' ')"
else
  fetch "wasi-sysroot-$WASI_SDK_VERSION.tar.gz"; fetch "libclang_rt-$WASI_SDK_VERSION.tar.gz"
  tar -xzf "$cache/wasi-sysroot-$WASI_SDK_VERSION.tar.gz" -C "$work" \
    "wasi-sysroot-$WASI_SDK_VERSION/lib/wasm32-wasip1" "wasi-sysroot-$WASI_SDK_VERSION/VERSION"
  tar -xzf "$cache/libclang_rt-$WASI_SDK_VERSION.tar.gz" -C "$work" \
    "libclang_rt-$WASI_SDK_VERSION/wasm32-unknown-wasip1/libclang_rt.builtins.a"
  s=$out/wasi-sysroot; rm -rf "$s"; mkdir -p "$s/lib" "$s/licenses"
  cp -R "$work/wasi-sysroot-$WASI_SDK_VERSION/lib/wasm32-wasip1" "$s/lib/"
  # LTO bitcode and shared libraries: FPC links neither
  find "$s/lib" -name llvm-lto -type d -prune -exec rm -rf {} +
  find "$s/lib" -name '*.so' -type f -exec rm -f {} +
  # compiler-rt's builtins next to libc, so one -Fl finds both ({$linklib clang_rt.builtins})
  cp "$work/libclang_rt-$WASI_SDK_VERSION/wasm32-unknown-wasip1/libclang_rt.builtins.a" "$s/lib/wasm32-wasip1/"
  cp "$work/wasi-sysroot-$WASI_SDK_VERSION/VERSION" "$s/VERSION"
  for f in wasi-libc wasi-libc-apache-llvm wasi-libc-apache wasi-libc-mit musl musl-fts cloudlibc libcxx libcxxabi \
           libunwind compiler-rt; do cp "$lic/$f.txt" "$s/licenses/"; done
  echo "wasi-sysroot: $(du -sk "$s" | cut -f1) KiB, $(find "$s/lib" -name '*.a' | wc -l | tr -d ' ') archives"
fi
