#!/bin/sh
# release-notes.sh TAG — release body.
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
tag=${1:?usage: release-notes.sh TAG}
vdir=$here/versions/${tag%%[-+]*}
. "$vdir/toolchain.conf"
id=$(echo "$tag" | sed 's/-b\([0-9][0-9]*\)$/+\1/')
n=$(find "$vdir/patches" -name '*.patch' | wc -l | tr -d ' ')
if ! sha=$(git -C "$here" rev-parse --verify --quiet "refs/tags/${tag}^{commit}" 2>/dev/null); then
  sha=$(git -C "$here" rev-parse --verify HEAD)
  echo "release-notes.sh: tag $tag not found locally; using HEAD ($sha)" >&2
fi
wasi=
if [ -n "${WASI_SDK_TARGETS:-}" ]; then
  wasi="
wasm-ld (in each host archive) and the C libraries in the units of $WASI_SDK_TARGETS are wasi-sdk \
$(sed -n 's/^WASI_SDK_VERSION=//p' "$here/scripts/wasi-sdk.sh")'s prebuilt builds."
fi
if [ -n "${WASM_EXNREF_TARGETS:-}" ]; then
  wasi="$wasi
\`$WASM_EXNREF_TARGETS\` also ships native WebAssembly exception (\`exnref\`) units, selected with \`-CTwasmexceptions\`."
fi
upgrade=
if [ -n "${FPC_UPGRADE_NOTE:-}" ]; then
  upgrade="
$FPC_UPGRADE_NOTE
"
fi
cat <<NOTES
FPC $id (\`fpc -iW\`) for Linux, macOS and Windows, with every cross compiler each host can build from free tools.
Targets per host: [MATRIX.md](https://github.com/$TOOLCHAIN_REPO/blob/$tag/versions/$FPC_VERSION/MATRIX.md).
$upgrade
Built from FPC \`$FPC_SOURCE_COMMIT\` with [$n patches](https://github.com/$TOOLCHAIN_REPO/blob/$tag/versions/$FPC_VERSION/patches/README.md).
The \`-source\` archive contains the complete source. The GNU binutils source is in \`binutils-2.42.tar.xz\`.$wasi

GitHub Actions:

    - uses: $TOOLCHAIN_REPO@$sha # $tag
      with:
        version: $tag
        targets: x86_64-win64   # optional

Linux and macOS:

    curl -fsSLO https://raw.githubusercontent.com/$TOOLCHAIN_REPO/$tag/scripts/install.sh
    sh install.sh $tag

Windows:

    iwr https://raw.githubusercontent.com/$TOOLCHAIN_REPO/$tag/scripts/install.ps1 -OutFile install.ps1
    ./install.ps1 -Identity '$tag'
NOTES
