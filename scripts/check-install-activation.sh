#!/bin/sh
# check-install-activation.sh — install.sh makes each new build the active one for its version.
#
#   check-install-activation.sh
#
# Installs stand-in builds (shell scripts that print their identity, no compiler) with --from-dir into a
# temporary root: two builds of one version in turn, the first again, one with --no-activate, and one with
# an mv that has neither -T nor -h.
# After each, toolchains/<version> must point at the expected build, nothing may be left beside it or
# inside another build, and fpc-<version> must run that build. The link must also have been renamed over,
# never removed or linked onto, except with that last mv: rm and ln on PATH log what install.sh removes and
# where it links. Last, a build whose compiler reports another identity, and a reinstall of the active build
# whose front end does not run, must fail to install and leave the active build as it was. Each build's
# lib/fpc/<version>/ must run the build's own fpcres, wasa and wasmtool, and have no fpcjres or postw32, which the
# stand-ins lack, and bin/ppcx64-<version> must start the compiler from there: a compiler looks for the programs it
# runs in its own directory, which is lib/fpc/<version>/ on Linux and the directory it was started from on macOS. An
# install also gives those links to builds an older install.sh installed, turns its linked ppcx64-<version> into a
# script, and fpc-toolchain doctor then reports nothing missing, and a removed link with its ln -s. smoke.sh's
# <host>:fpcres row checks a real build with another fpcres first on PATH. With --default, the plain bin/fpc must
# reach the default version's compiler, also after the default moves to another version, where the stand-in driver
# looks for ppcx64 as macOS's does (its own directory, the path it was started by, then the one in STANDIN_PATH_PPC
# for PATH); a bin/ppcx64 that is not install.sh's stays, with a warning. A .tar.xz with a build and its units
# installs with xz, and without it where tar reads xz itself, as macOS's does; elsewhere install.sh says that it
# needs xz. Needs xz for its test archives, and no network.
set -eu

here=$(cd "$(dirname "$0")" && pwd)
work=$(cd "$(mktemp -d "${TMPDIR:-/tmp}/fpc-activation.XXXXXX")" && pwd)
trap 'rm -rf "$work"' EXIT
root=$work/root
fails=0

# stand-in IDENTITY: an unpacked build tree for host "test-host" whose tools print IDENTITY
standin() {
  dir=$work/src/$1; ver=${1%%[-+]*}
  mkdir -p "$dir/bin" "$dir/lib/fpc/$ver/units" "$dir/share/fpc-toolchain"
  printf 'identity=%s\nhost=test-host\n' "$1" > "$dir/share/fpc-toolchain/BUILDINFO"
  printf '# target\tstatus\thosts\tbinutils\tmake args\n' > "$dir/share/fpc-toolchain/targets.tsv"
  # --dir: the directory it was started from, which macOS gives a compiler as its own
  printf '#!/bin/sh\n[ "$1" = --dir ] && { cd "$(dirname "$0")" && pwd; exit 0; }\necho %s\n' "$1" > "$dir/lib/fpc/$ver/ppcx64"
  # the driver: with STANDIN_PATH_PPC set, it runs ppcx64 from the directory it was started from, else that one
  # (macOS's lookup, with STANDIN_PATH_PPC standing for PATH); without, it prints IDENTITY
  printf '#!/bin/sh\nif [ -n "${STANDIN_PATH_PPC:-}" ]; then d=$(dirname "$0"); [ -x "$d/ppcx64" ] && exec "$d/ppcx64" "$@"; exec "$STANDIN_PATH_PPC" "$@"; fi\necho %s\n' "$1" > "$dir/bin/fpc"
  for t in fpcres wasa wasmtool; do printf '#!/bin/sh\necho %s\n' "$1" > "$dir/bin/$t"; chmod +x "$dir/bin/$t"; done
  # fpcmkcfg -d ... -o FILE: write an empty config
  printf '#!/bin/sh\nwhile [ $# -gt 0 ]; do [ "$1" = -o ] && : > "$2"; shift; done\n' > "$dir/bin/fpcmkcfg"
  chmod +x "$dir/lib/fpc/$ver/ppcx64" "$dir/bin/fpc" "$dir/bin/fpcmkcfg"
  echo "$dir"
}

# rm that logs "rm PATH" for each path it is given, and ln that logs "ln TARGET" for the link it makes
mkdir "$work/watch"
printf '#!/bin/sh\nfor a in "$@"; do printf "rm %%s\\n" "$a"; done >> "%s"\nexec %s "$@"\n' \
  "$work/watch.log" "$(command -v rm)" > "$work/watch/rm"
printf '#!/bin/sh\nfor a in "$@"; do last=$a; done\nprintf "ln %%s\\n" "$last" >> "%s"\nexec %s "$@"\n' \
  "$work/watch.log" "$(command -v ln)" > "$work/watch/ln"
chmod +x "$work/watch/rm" "$work/watch/ln"

install() {
  : > "$work/watch.log"
  PATH=$work/watch:$PATH sh "$here/install.sh" --root "$root" --host test-host "$@" > "$work/out.txt" 2>&1 \
    || { cat "$work/out.txt"; exit 1; }
}

expect_active() { # VERSION IDENTITY STEP [relinked: the link was removed and linked again]
  got=$(readlink "$root/toolchains/$1" || echo none)
  if [ "$got" != "$2" ]; then echo "FAIL $3: toolchains/$1 -> $got, expected $2"; fails=$((fails + 1)); fi
  stray=$(find "$root/toolchains" -mindepth 1 -maxdepth 2 -name "$1.new")
  if [ -n "$stray" ]; then echo "FAIL $3: leftover $stray"; fails=$((fails + 1)); fi
  ran=$("$root/bin/fpc-$1" -iW 2>&1) || ran="a failure (exit $?)"
  if [ "$ran" != "$2" ]; then echo "FAIL $3: fpc-$1 runs $ran, expected $2"; fails=$((fails + 1)); fi
  ran=$("$root/bin/ppcx64-$1" -iW 2>&1) || ran="a failure (exit $?)"
  if [ "$ran" != "$2" ]; then echo "FAIL $3: ppcx64-$1 runs $ran, expected $2"; fails=$((fails + 1)); fi
  ran=$("$root/bin/ppcx64-$1" --dir 2>&1) || ran="a failure (exit $?)"
  if [ "$ran" != "$root/toolchains/$1/lib/fpc/$1" ]; then
    echo "FAIL $3: ppcx64-$1 starts the compiler from $ran, not from its build's lib/fpc/$1"; fails=$((fails + 1))
  fi
  l=$root/toolchains/$2/lib/fpc/$1
  for t in fpcres wasa wasmtool; do
    if [ ! -e "$l/$t" ]; then ran=nothing; else ran=$("$l/$t" 2>&1) || ran="a failure (exit $?)"; fi
    if [ "$ran" != "$2" ]; then echo "FAIL $3: lib/fpc/$1/$t runs $ran, expected the build's bin/$t"; fails=$((fails + 1)); fi
  done
  for t in fpcjres postw32; do
    if [ -e "$l/$t" ] || [ -L "$l/$t" ]; then echo "FAIL $3: lib/fpc/$1/$t exists, but the build has no bin/$t"; fails=$((fails + 1)); fi
  done
  relinked=no
  grep -qxF -e "rm $root/toolchains/$1" -e "ln $root/toolchains/$1" "$work/watch.log" && relinked=yes
  if [ "$relinked" = yes ] && [ "${4:-}" != relinked ]; then
    echo "FAIL $3: toolchains/$1 was removed or linked onto, not renamed over"; fails=$((fails + 1))
  elif [ "$relinked" = no ] && [ "${4:-}" = relinked ]; then
    echo "FAIL $3: toolchains/$1 was not linked again by the fallback"; fails=$((fails + 1))
  fi
}

install --from-dir "$(standin 3.3.1+1)"; expect_active 3.3.1 3.3.1+1 'first build of a version'
install --from-dir "$(standin 3.3.1+2)"; expect_active 3.3.1 3.3.1+2 'second build of the same version'
install --from-dir "$work/src/3.3.1+1"; expect_active 3.3.1 3.3.1+1 'the first build again'
install --no-activate --from-dir "$(standin 3.3.1+3)"; expect_active 3.3.1 3.3.1+1 'a build with --no-activate'

# An mv with neither -T nor -h, such as OpenBSD's or BusyBox 1.31's: install.sh falls back to removing
# the link and linking again.
mkdir "$work/shim"
printf '#!/bin/sh\ncase " $* " in *" -fT "*|*" -fh "*) exit 1 ;; esac\nexec %s "$@"\n' "$(command -v mv)" > "$work/shim/mv"
chmod +x "$work/shim/mv"
# (in a subshell: some shells keep an assignment before a function call)
(PATH=$work/shim:$PATH; install --from-dir "$work/src/3.3.1+2"); expect_active 3.3.1 3.3.1+2 'without mv -T or -h' relinked

# A build whose compiler reports another identity: install.sh fails and 3.3.1+2 stays active.
bad=$(standin 3.3.1+4); printf '#!/bin/sh\necho 3.3.1+0\n' > "$bad/lib/fpc/3.3.1/ppcx64"
: > "$work/watch.log"
if sh "$here/install.sh" --root "$root" --host test-host --from-dir "$bad" > "$work/out.txt" 2>&1; then
  echo "FAIL a build that reports another identity: install.sh exited 0"; fails=$((fails + 1))
fi
expect_active 3.3.1 3.3.1+2 'a build that reports another identity'

# A reinstall of the active 3.3.1+2 whose front end does not run: install.sh fails before it replaces the
# active build's directory, so fpc-3.3.1 still runs the original.
same=$work/src/same/3.3.1+2; mkdir -p "$work/src/same"; cp -R "$work/src/3.3.1+2" "$same"
printf '#!/bin/sh\nexit 1\n' > "$same/bin/fpc"
: > "$work/watch.log"
if sh "$here/install.sh" --root "$root" --host test-host --from-dir "$same" > "$work/out.txt" 2>&1; then
  echo "FAIL a reinstall of the active build that does not run: install.sh exited 0"; fails=$((fails + 1))
fi
expect_active 3.3.1 3.3.1+2 'a reinstall of the active build that does not run'
if [ -e "$root/toolchains/3.3.1+2.new" ]; then echo "FAIL a rejected build left 3.3.1+2.new"; fails=$((fails + 1)); fi

# A build an older install.sh installed, without the links, gets them at the next install of any build; and a
# ppcx64-<version> that an older install.sh made as a link becomes a script, the compiler it pointed at unchanged.
find "$root/toolchains/3.3.1+1/lib/fpc/3.3.1" "$root/toolchains/3.3.1+2/lib/fpc/3.3.1" -type l -exec rm -f {} +
rm -f "$root/bin/ppcx64-3.3.1"; ln -s ../toolchains/3.3.1/lib/fpc/3.3.1/ppcx64 "$root/bin/ppcx64-3.3.1"
before=$(cat "$root/toolchains/3.3.1+2/lib/fpc/3.3.1/ppcx64")
install --no-activate --from-dir "$(standin 3.3.1+5)"; expect_active 3.3.1 3.3.1+2 'an install after an older install.sh'
if [ -L "$root/bin/ppcx64-3.3.1" ] || [ "$(cat "$root/toolchains/3.3.1+2/lib/fpc/3.3.1/ppcx64")" != "$before" ]; then
  echo "FAIL an install after an older install.sh: ppcx64-3.3.1 is still a link, or the compiler changed"; fails=$((fails + 1))
fi
if [ ! -e "$root/toolchains/3.3.1+1/lib/fpc/3.3.1/fpcres" ]; then
  echo "FAIL an install after an older install.sh: inactive 3.3.1+1 did not get its links"; fails=$((fails + 1))
fi

# fpc-toolchain doctor: nothing missing, then the ln -s for a link that is
if FPC_TOOLCHAIN_ROOT=$root sh "$here/fpc-toolchain" doctor | grep -q MISSING; then
  echo "FAIL doctor reports a link missing after an install"; fails=$((fails + 1))
fi
rm -f "$root/toolchains/3.3.1+2/lib/fpc/3.3.1/wasa"
FPC_TOOLCHAIN_ROOT=$root sh "$here/fpc-toolchain" doctor > "$work/doctor.txt"
if ! grep -qF "MISSING 3.3.1+2: lib/fpc/3.3.1/wasa, so its compilers run the wasa on PATH; fix: ln -s ../../../bin/wasa \"$root/toolchains/3.3.1+2/lib/fpc/3.3.1/wasa\"" "$work/doctor.txt"; then
  echo "FAIL doctor does not report the missing lib/fpc/3.3.1/wasa of 3.3.1+2 with its fix:"; cat "$work/doctor.txt"; fails=$((fails + 1))
fi

# --default: bin/ppcx64 runs the default version's active compiler from its lib/fpc/<version>/, because the plain
# fpc, a link to the build's driver, looks for it in bin/ on macOS; a ppcx64 there that is not ours stays as it is
printf '#!/bin/sh\necho the ppcx64 on PATH\n' > "$work/path-ppcx64"; chmod +x "$work/path-ppcx64"
install --default --from-dir "$(standin 3.2.4+1)"
ran=$(STANDIN_PATH_PPC=$work/path-ppcx64 "$root/bin/fpc" -iW 2>&1) || ran="a failure (exit $?)"
if [ "$ran" != 3.2.4+1 ]; then echo "FAIL --default: the plain fpc runs $ran, expected 3.2.4+1"; fails=$((fails + 1)); fi
ran=$("$root/bin/ppcx64" --dir 2>&1) || ran="a failure (exit $?)"
if [ "$ran" != "$root/toolchains/3.2.4/lib/fpc/3.2.4" ]; then
  echo "FAIL --default: bin/ppcx64 starts the compiler from $ran, not from lib/fpc/3.2.4"; fails=$((fails + 1))
fi
install --default --from-dir "$(standin 3.3.1+6)"
ran=$(STANDIN_PATH_PPC=$work/path-ppcx64 "$root/bin/fpc" -iW 2>&1) || ran="a failure (exit $?)"
if [ "$ran" != 3.3.1+6 ]; then echo "FAIL --default to another version: the plain fpc runs $ran, expected 3.3.1+6"; fails=$((fails + 1)); fi
rm -f "$root/bin/ppcx64"; printf '#!/bin/sh\necho mine\n' > "$root/bin/ppcx64"; chmod +x "$root/bin/ppcx64"
install --no-activate --from-dir "$(standin 3.3.1+7)"
if [ "$("$root/bin/ppcx64")" != mine ]; then echo "FAIL an install replaced a bin/ppcx64 that is not its own"; fails=$((fails + 1)); fi
if ! grep -q "bin/ppcx64 is not fpc-toolchain's" "$work/out.txt"; then
  echo "FAIL an install kept a bin/ppcx64 that is not its own without a warning"; fails=$((fails + 1))
fi

# native WebAssembly exception units (exnref): fpc.cfg adds -Fu under FPC_WASM_EXNREF_EXCEPTIONS (excluding
# wasip1threads, with exnref/* before exnref/rtl so AddPath prepends rtl ahead of *) only when units/<target>/exnref exists
exn=$(standin 3.3.1+8)
mkdir -p "$exn/lib/fpc/3.3.1/units/wasm32-wasip1/exnref/rtl"
install --no-activate --from-dir "$exn"
exncfg=$root/toolchains/3.3.1+8/etc/fpc.cfg
printf '#IFDEF CPUWASM32\n#IFDEF WASIP1\n#IFNDEF WASIP1THREADS\n#IFDEF FPC_WASM_EXNREF_EXCEPTIONS\n-Fu%s/toolchains/3.3.1+8/lib/fpc/3.3.1/units/wasm32-wasip1/exnref/*\n-Fu%s/toolchains/3.3.1+8/lib/fpc/3.3.1/units/wasm32-wasip1/exnref/rtl\n#ENDIF\n#ENDIF\n#ENDIF\n#ENDIF\n' "$root" "$root" > "$work/exn.want"
if ! awk 'NR==FNR { want = want $0 "\n"; next } { got = got $0 "\n" } END { exit !index(got, want) }' "$work/exn.want" "$exncfg"; then
  echo "FAIL install.sh did not add the expected exnref block to fpc.cfg"; cat "$exncfg"; fails=$((fails + 1))
fi
if grep -qF '#IFDEF FPC_WASM_EXNREF_EXCEPTIONS' "$root/toolchains/3.3.1+7/etc/fpc.cfg"; then
  echo "FAIL install.sh added exnref -Fu entries to a build without units/wasm32-wasip1/exnref"; fails=$((fails + 1))
fi

# --from FILE.tar.xz, with xz on PATH and then without: PATH is one directory that links every other program
arc=$work/arc; host_arc=fpc-3.3.1-b9-test-host units_arc=fpc-3.3.1-b9-units-test-target
mkdir -p "$arc/units/test-target/rtl"; : > "$arc/units/test-target/rtl/system.ppu"
tar -cf - -C "$(dirname "$(standin 3.3.1+9)")" 3.3.1+9 | xz > "$arc/$host_arc.tar.xz"
tar -cf - -C "$arc/units" test-target | xz > "$arc/$units_arc.tar.xz"
mkdir "$work/noxz"
echo "$PATH" | tr ':' '\n' | while read -r d; do
  find "$d/" -maxdepth 1 ! -type d ! -name xz -exec ln -s {} "$work/noxz/" \; 2>/dev/null || true
done
ppu=$root/toolchains/3.3.1+9/lib/fpc/3.3.1/units/test-target/rtl/system.ppu
install --from "$arc/$host_arc.tar.xz" --targets test-target; expect_active 3.3.1 3.3.1+9 'an archive, with xz'
[ -f "$ppu" ] || { echo "FAIL an archive, with xz: no units"; fails=$((fails + 1)); }
rm -rf "$root/toolchains/3.3.1+9"
if (PATH=$work/noxz; command -v xz) >/dev/null; then echo "FAIL xz is still on the PATH without it"; fails=$((fails + 1)); fi
case $(tar --version) in
  *liblzma*)
    (PATH=$work/noxz; install --from "$arc/$host_arc.tar.xz" --targets test-target)
    expect_active 3.3.1 3.3.1+9 'an archive, without xz'
    [ -f "$ppu" ] || { echo "FAIL an archive, without xz: no units"; fails=$((fails + 1)); } ;;
  *)
    if [ "$(uname -s)" = Darwin ]; then
      echo "FAIL tar on this macOS has no liblzma, so nothing checks an install without xz"; fails=$((fails + 1))
    fi
    if ! PATH=$work/noxz sh "$here/install.sh" --root "$root" --host test-host --no-activate \
      --from-dir "$(standin 3.3.1+10)" 3.3.1+10 > "$work/out.txt" 2>&1; then
      echo "FAIL --from-dir, without xz:"; cat "$work/out.txt"; fails=$((fails + 1))
    fi
    if PATH=$work/noxz sh "$here/install.sh" --root "$root" --host test-host --from "$arc/$host_arc.tar.xz" > "$work/out.txt" 2>&1; then
      echo "FAIL an archive, without xz: install.sh exited 0"; fails=$((fails + 1))
    elif ! grep -q "install.sh: needs xz" "$work/out.txt"; then
      echo "FAIL an archive, without xz: install.sh does not say what is missing:"; cat "$work/out.txt"; fails=$((fails + 1))
    fi ;;
esac

if [ $fails -gt 0 ]; then echo "$fails activation check(s) failed"; exit 1; fi
echo "install.sh activation checks passed"
