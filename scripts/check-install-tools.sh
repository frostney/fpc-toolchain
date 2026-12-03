#!/bin/sh
# check-install-tools.sh — install.sh puts the programs a build's compilers run in the compilers' own directory.
#
#   check-install-tools.sh
#
# A compiler looks for fpcres (and wasa, wasmtool, postw32, fpcjres) in -FD, its own directory, then PATH; on Linux
# its own directory is lib/fpc/<version>/, while the build has them in bin/. Installs a stand-in build (shell
# scripts that print their identity, no compiler) whose bin/ has fpcres, wasa and wasmtool, with --from-dir into a
# temporary root. Each of those must then run from lib/fpc/<version>/ as the build's own, and fpcjres and postw32,
# which the stand-in lacks, must not be there. smoke.sh's <host>:fpcres row checks a real build with another fpcres
# first on PATH. Needs no network.
set -eu

here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/fpc-tools.XXXXXX")
trap 'rm -rf "$work"' EXIT
fails=0

id=3.3.1+1; ver=3.3.1; src=$work/src
mkdir -p "$src/bin" "$src/lib/fpc/$ver/units" "$src/share/fpc-toolchain"
printf 'identity=%s\nhost=test-host\n' "$id" > "$src/share/fpc-toolchain/BUILDINFO"
printf '# target\tstatus\thosts\tbinutils\tmake args\n' > "$src/share/fpc-toolchain/targets.tsv"
for f in lib/fpc/$ver/ppcx64 bin/fpc bin/fpcres bin/wasa bin/wasmtool; do printf '#!/bin/sh\necho %s\n' "$id" > "$src/$f"; done
# fpcmkcfg -d ... -o FILE: write an empty config
printf '#!/bin/sh\nwhile [ $# -gt 0 ]; do [ "$1" = -o ] && : > "$2"; shift; done\n' > "$src/bin/fpcmkcfg"
chmod +x "$src/lib/fpc/$ver/ppcx64" "$src/bin/"*

sh "$here/install.sh" --root "$work/root" --host test-host --from-dir "$src" > "$work/out.txt" 2>&1 \
  || { cat "$work/out.txt"; exit 1; }
l=$work/root/toolchains/$id/lib/fpc/$ver
for t in fpcres wasa wasmtool; do
  if [ ! -e "$l/$t" ]; then ran=nothing; else ran=$("$l/$t" 2>&1) || ran="a failure (exit $?)"; fi
  if [ "$ran" != "$id" ]; then echo "FAIL lib/fpc/$ver/$t runs $ran, expected the build's own bin/$t"; fails=$((fails + 1)); fi
done
for t in fpcjres postw32; do
  if [ -e "$l/$t" ] || [ -L "$l/$t" ]; then echo "FAIL lib/fpc/$ver/$t exists, but the build has no bin/$t"; fails=$((fails + 1)); fi
done

if [ $fails -gt 0 ]; then echo "$fails tool check(s) failed"; exit 1; fi
echo "install.sh tool checks passed"
