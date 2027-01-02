#!/usr/bin/env bash
# smoke.sh — hello world for every target an installed toolchain has units for.
#
#   scripts/smoke.sh --fpc CMD --out DIR [--targets a,b,c] [--emulators]
#
#   --fpc CMD     compiler front-end to test, e.g. ~/.local/share/fpc-toolchains/bin/fpc-3.3.1
#   --out DIR     scratch dir; writes DIR/smoke.tsv: target, compile, link, run, detail
#   --targets     restrict to these targets (default: all units/<target> dirs of the build)
#   --emulators   run the binaries: native, qemu-<cpu>(-static), wine, wasmtime when available
# Linking is attempted for every target except embedded/freertos (board/SDK specific); failures of
# class `sdk` targets are expected and reported as such.
# On a Linux host, the row <host>:threads (selectable with --targets) builds a program with threadvars and a
# thread and a library with threadvars that it loads, and runs them: threadvars must be per thread, in the library
# too where the RTL keeps them in TLS sections (FPC_SECTION_THREADVARS).
# On every POSIX host, the row <host>:fpcres (selectable with --targets) builds a program with a resource, with an
# fpcres that fails first on PATH, through --fpc and, when --fpc is a front-end fpc-<version>, through
# fpc -V<version>, and runs it: the build must compile its resources with its own fpcres. Its detail names the ways
# it took (fe v); on macOS only v tests the compiler's directory.
# On a host its build lists in SMOKE_QUOTEDPATH, the row <host>:quotedpath (selectable with --targets) builds a unit
# and a program into a directory whose name holds a single quote and a space, three ways (default, -ap, -s and its
# ppas.sh), and runs the program: the compiler must quote such paths for /bin/sh.
# On a host its build lists in SMOKE_REPEATABLE, the row <host>:repeatable (selectable with --targets) compiles a unit
# for x86_64-linux, x86_64-win64 and i386-win32, as far as they are installed, with the compiler's memory at chosen
# addresses, compares each object file with the one it writes otherwise, and runs the host's program (patch 0201, #97).
# On a host its build lists in SMOKE_LIBRARY, the row <host>:library (selectable with --targets) builds a shared
# library and a C program that loads it (smoke-library/), with the host's C compiler, and runs that program, which
# checks what the library does to its host and how the host's threads can use it (issues #117 and #118).
# On a host its build lists in SMOKE_LIBEXIT, the row <host>:libexit (selectable with --targets) builds a library that
# gives a handler to C's atexit and a C program that loads and unloads it (smoke-libexit/), and runs that (#219).
# On a host its build lists in SMOKE_CRECORD, the row <host>:crecord (selectable with --targets) builds a Pascal program
# with a C file (smoke-crecord/), with the host's C compiler, and runs it: the two pass records to each other (#197).
# On a host its build lists in SMOKE_FRAMEINFO, the row <host>:frameinfo (selectable with --targets) builds a program
# with debug information (smoke-frameinfo/) and compares .debug_frame with what the code does to the stack (#194).
# With --emulators on Linux, the row arm-linux:tlslib (selectable with --targets) loads a library for 32-bit ARM that has
# thread variables and calls it in two threads (smoke-tlslib/), when the build lists the target in SMOKE_TLSLIB. If it
# also lists it in SMOKE_THUMB, the row does the same with Thumb code (issue #258).
# With --emulators on Linux, the row arm-linux:thumb1 (selectable with --targets) builds programs and a library as Thumb
# code for processors before Thumb-2 and runs them (smoke-thumb1/), when the build lists the target in SMOKE_THUMB1
# (issue #259).
# With --emulators on Linux, the row arm-linux:cexit (selectable with --targets) builds smoke-cexit.pas for 32-bit ARM
# with that target's C library and runs it, when the build lists the target in SMOKE_CEXIT (issue #283).
# With --emulators on Linux, the rows riscv64-linux:libinit and loongarch64-linux:libinit (selectable with --targets)
# load a library with that target's C library and unload it (smoke-libinit/), when the build lists the target in
# SMOKE_LIBINIT (issue #288).
# On a host its build lists in SMOKE_SONAME, the row <host>:soname (selectable with --targets) builds a library with a
# file name of 83 characters and reads its soname back with readelf: it must be the whole file name (issue #130).
# On a host its build lists in SMOKE_GENHEADER, the row <host>:genheader (selectable with --targets) compiles a unit
# with a generic function and a program that uses it (smoke-genheader/) into 60 directories, and runs the program.
# Each check program next to this script, smoke-<name>.pas, gives the row <target>:<name> for each target in the
# build's SMOKE_<NAME> (the keys of its toolchain.conf, versions/<version>/toolchain.conf here): it is built with the
# options of its `{ %OPT=... }` first line, if it has one, wherever the hello world links, and run wherever the hello
# world runs, and must print "<name> ok". check-smoke.sh fails the row on any compile, link or run failure, whatever
# the target's class; with --emulators, the host's own target fails when its row is missing or did not run. A build
# without the key, such as 3.2.4 for testsize, gets no row. Each check compile is stopped after 300 s, and each
# program run here after 120 s. A program whose first line is `{ %NEEDLIBC }` links the C library, which the build
# has for no Linux target: of those, it is built for the host's own only (cexit also for arm-linux, see above). A
# companion directory smoke-<name>/ provides unit sources only to the first compile. The linking compile must load their
# compiled units from the target output directory.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)

fpc='' out='' only='' emu=0
while [ $# -gt 0 ]; do
  case $1 in
    --fpc) fpc=$2; shift 2 ;; --out) out=$2; shift 2 ;;
    --targets) only=$2; shift 2 ;; --emulators) emu=1; shift ;;
    *) echo "unknown $1" >&2; exit 2 ;;
  esac
done
[ -n "$fpc" ] && [ -n "$out" ] || { echo "need --fpc and --out" >&2; exit 2; }
mkdir -p "$out"; out=$(cd "$out" && pwd)

# locate the build behind the front-end
ver=$($fpc -iV); tree=
case $fpc in
  */fpc-[0-9]*) tree=$(cd "$(dirname "$fpc")/../toolchains/$ver" && pwd -P) ;;
  *) tree=$(cd "$(dirname "$(command -v "${fpc%% *}")")/.." && pwd -P) ;;
esac
units=$tree/lib/fpc/$ver/units
[ -d "$units" ] || units=$tree/units
tsv=$tree/share/fpc-toolchain/targets.tsv
field() { awk -F'\t' -v t="$1" -v c="$2" '$0 !~ /^#/ && $1==t {print $c; exit}' "$tsv"; }
# the check programs and their targets, as name=target,target,...
checks=()
for f in "$here"/smoke-*.pas; do
  [ -e "$f" ] || continue
  n=$(basename "$f" .pas); n=${n#smoke-}
  key=SMOKE_$(echo "$n" | tr '[:lower:]' '[:upper:]')
  tl=$(sed -n "s/^$key=//p" "$tree/share/fpc-toolchain/toolchain.conf" 2>/dev/null)
  [ -n "$tl" ] && checks+=("$n=$tl")
done

# limit SECS CMD...: run CMD, with no input, in a process group of its own and stop the whole group, the compiler the
# driver started included, after SECS seconds (exit 124), so a compiler or a program that never finishes fails its
# row instead of holding the job. An interrupt (INT, TERM, HUP) stops the group too, and then limit itself dies of it,
# so the shell stops the whole run as it would without limit. perl: macOS has no timeout.
limit() {
  perl -e 'my $t = shift; my $p = 0;
    my $stop = sub { if ($p) { kill "TERM", -$p; sleep 2; kill "KILL", -$p } };
    $SIG{ALRM} = sub { $stop->(); exit 124 };
    for my $s (qw(INT TERM HUP)) { $SIG{$s} = sub { $stop->(); $SIG{$s} = "DEFAULT"; kill $s, $$; exit 128 } }
    $p = fork // die "fork: $!\n";
    if (!$p) {
      $SIG{$_} = "DEFAULT" for qw(INT TERM HUP ALRM);
      setpgrp(0, 0); open STDIN, "<", "/dev/null";
      exec { $ARGV[0] } @ARGV or do { print STDERR "$ARGV[0]: $!\n"; exit 127 };
    }
    alarm $t; waitpid($p, 0); exit($? & 127 ? 128 + ($? & 127) : $? >> 8)' "$@"
}

# check_row NAME: the row <target>:NAME of the target in the loop below ($t, $d, $opts, $r, $runner): built where
# its hello world linked, run where it ran; on the host's own target it must run
check_row() {
  local n=$1 f="$here/smoke-$1.pas" nc nl nr=- nd='' nexe ntxt xo
  xo=$(sed -n '1s/^{ %OPT=\(.*\) }$/\1/p' "$f")
  cp "$f" "$d/$n.pas"
  local compile_opts=("${opts[@]}")
  if [ -d "$here/smoke-$n" ]; then compile_opts+=("-Fu$here/smoke-$n"); fi
  # a check can include another one
  compile_opts+=("-Fi$here")
  # For x86 targets other than win64 the compiler holds a Currency constant as a floating-point number. A compiler
  # that runs on ARM64, and the one for x86_64 on 64-bit Windows, has only Double for it: no more than 53 bits. Those of
  # 3.2.4 have 80 bits: on a Mac with ARM64 they run through Rosetta.
  case $ver:$cpu-$os:$hostcpu-$hostos in
    3.2.4:*|*-win64:*) ;;
    *:i386-*:aarch64-*|*:x86_64-*:aarch64-*|*:x86_64-*:x86_64-win64) xo="$xo -dCURRENCY_CONSTANTS_ARE_DOUBLE" ;;
  esac
  # $xo is a list of options: split it on purpose
  # shellcheck disable=SC2086
  if (cd "$d" && limit 300 $fpc "${compile_opts[@]}" $xo -Cn "$n.pas" > "$n.log" 2>&1); then nc=ok; else nc=FAIL$?; fi
  nl=-
  if [ "$nc" = ok ]; then
    # shellcheck disable=SC2086
    if (cd "$d" && limit 300 $fpc "${opts[@]}" "-Fi$here" $xo "$n.pas" > "$n.log" 2>&1); then nl=ok; else nl=FAIL$?; fi
  fi
  if [ "$nc" = FAIL124 ] || [ "$nl" = FAIL124 ]; then
    nd="the compiler did not finish in 300 s"
  elif [ "$nc" != ok ] || [ "$nl" != ok ]; then
    nd=$(grep -m1 -iE 'error|fatal' "$d/$n.log" | cut -c1-120)
  fi
  nc=${nc%%[0-9]*}; nl=${nl%%[0-9]*}
  if [ "$nl" = ok ]; then
    if [ "$r" = ok ]; then
      nexe=$(ls "$d/$n" "$d/$n.exe" "$d/$n.wasm" 2>/dev/null | head -n 1)
      if ntxt=$(cd "$d" && WINEDEBUG=-all limit 120 $runner "$nexe" 2>&1) && echo "$ntxt" | grep -q "$n ok"; then nr=ok
      else nr=FAIL; fi
      nd=$(echo "$ntxt" | tail -n 1 | cut -c1-120)
    elif [ "$r" = no-emulator ]; then nr=no-emulator; fi
    if [ $emu = 1 ] && [ "$t" = "$hostcpu-$hostos" ] && [ "$nr" != ok ] && [ "$nr" != FAIL ]; then
      nr=FAIL; nd="not run: the host's hello world did not run"; fi
  fi
  printf '%s\t%s\t%s\t%s\t%s\n' "$t:$n" "$nc" "$nl" "$nr" "$nd" >> "$out/smoke.tsv"
  printf '%-24s compile=%-4s link=%-9s run=%-11s %s\n' "$t:$n" "$nc" "$nl" "$nr" "$nd" >&2
}

hostcpu=$($fpc -iSP); hostos=$($fpc -iSO)
cat > "$out/hellounit.pas" <<'EOF'
unit hellounit;
interface
function Greeting: string;
implementation
function Greeting: string; begin Greeting := 'hello'; end;
end.
EOF
cat > "$out/hello.pas" <<'EOF'
program hello;
begin
  writeln('hello from ', {$I %FPCTARGETCPU%}, '-', {$I %FPCTARGETOS%}, ' fpc ', {$I %FPCVERSION%});
end.
EOF

printf 'target\tcompile\tlink\trun\tdetail\n' > "$out/smoke.tsv"
for td in "$units"/*/; do
  ud=$(basename "$td")
  # units can live in a directory other than <cpu>-<os> (UNITDIR= in targets.tsv, or the 8.3 os name)
  t=$(awk -F'\t' -v d="$ud" '$0 !~ /^#/ && (";" $5 ";") ~ (";UNITDIR=" d ";") {print $1; exit}' "$tsv")
  [ -n "$t" ] || case $ud in *-*) t=$ud ;; *) t=$(awk -F'\t' -v d="$ud" '$0 !~ /^#/ && $1 ~ ("-" d "$") {print $1; exit}' "$tsv") ;; esac
  [ -n "$t" ] || continue
  if [ -n "$only" ]; then case ",$only," in *",$t,"*) ;; *) continue ;; esac; fi
  cpu=${t%%-*}; os=${t#*-}; cls=$(field "$t" 2); margs=$(field "$t" 5)
  d=$out/$t; rm -rf "$d"; mkdir -p "$d"
  # compile inside the target's directory: some linker scripts name objects relative to it (mipsel-ps1)
  src=hello.pas
  opts=(-P"$cpu" -T"$os" -FE. -FU.)
  sub=$(echo "$margs" | tr ';' '\n' | sed -n 's/^SUBARCH=//p'); [ -n "$sub" ] && opts+=(-Cp"$sub")
  for o in $(echo "$margs" | tr ';' '\n' | sed -n 's/^CROSSOPT=//p'); do opts+=("$o"); done
  smoke=$(echo "$margs" | tr ';' '\n' | sed -n 's/^SMOKE=//p')
  if [ "$smoke" = unit ]; then src=hellounit.pas; nolinkunit=1; else nolinkunit=0
    for o in $smoke; do opts+=("$o"); done; fi
  cp "$out/hello.pas" "$out/hellounit.pas" "$d/"
  nolink=0
  case $os in embedded|freertos) nolink=1 ;; esac
  # compile + assemble only first (proves compiler, units and assembler)
  [ $nolinkunit = 1 ] && nolink=1
  if (cd "$d" && $fpc "${opts[@]}" -Cn "$src" > compile.log 2>&1); then c=ok; else c=FAIL; fi
  l=-; r=-; detail=
  if [ $c = ok ] && [ $nolink = 0 ]; then
    if (cd "$d" && $fpc "${opts[@]}" "$src" > link.log 2>&1); then l=ok
    else l=FAIL; [ "$cls" = sdk ] && l=needs-sdk; [ "$cls" = clang ] && case $os in darwin|ios|iphonesim) l=needs-sdk ;; esac
         detail=$(grep -m1 -iE 'error|fatal' "$d/link.log" | cut -c1-120); fi
  elif [ $c = FAIL ]; then
    detail=$(grep -m1 -iE 'error|fatal' "$d/compile.log" | cut -c1-120)
  fi
  runner=
  if [ $emu = 1 ] && [ "$l" = ok ]; then
    exe=$(ls "$d"/hello "$d"/hello.exe "$d"/hello.wasm 2>/dev/null | head -n 1)
    if [ "$cpu" = "$hostcpu" ] && [ "$os" = "$hostos" ]; then runner=
    else
      case $os in
        win64|win32) command -v wine >/dev/null 2>&1 && runner="wine" ; [ "$cpu" = aarch64 ] && runner= ;;
        # the programs find the directory they run in under names with a drive, as a host on Windows gives them
        wasip1) command -v wasmtime >/dev/null 2>&1 && runner='wasmtime run --dir .::C:/smoke --dir .::E:\smoke\ --dir .::D:' ;;
        # wasmtime 49 dropped wasi-threads (-S threads), so wasip1threads binaries are linked, not run
        darwin) [ "$hostos" = darwin ] && { [ "$cpu" = "$hostcpu" ] || [ "$cpu" = x86_64 ]; } && runner="env" ;;   # x86_64 via Rosetta 2
        linux)
          q=$cpu
          case $cpu in x86_64) q=x86_64 ;; i386) q=i386 ;; powerpc) q=ppc ;; powerpc64) q=ppc64 ;; sparc) q=sparc32plus ;; esac
          for qc in qemu-$q-static qemu-$q; do command -v "$qc" >/dev/null 2>&1 && { runner=$qc; break; }; done ;;
      esac
    fi
    if [ -n "$runner" ] || { [ "$cpu" = "$hostcpu" ] && [ "$os" = "$hostos" ]; }; then
      if txt=$(cd "$d" && WINEDEBUG=-all limit 120 $runner "$exe" 2>&1) && echo "$txt" | grep -q "hello from"; then
        r=ok; detail=$(echo "$txt" | grep -m1 "hello from")
      else r=FAIL; detail=$(echo "$txt" | tail -n 1 | cut -c1-120); fi
    else r=no-emulator; fi
  fi
  printf '%s\t%s\t%s\t%s\t%s\n' "$t" "$c" "$l" "$r" "$detail" >> "$out/smoke.tsv"
  printf '%-24s compile=%-4s link=%-9s run=%-11s %s\n' "$t" "$c" "$l" "$r" "$detail" >&2
  # the check programs for this target
  for ck in ${checks[@]+"${checks[@]}"}; do
    case ",${ck#*=}," in *",$t,"*) ;; *) continue ;; esac
    if [ "$os" = linux ] && [ "$t" != "$hostcpu-$hostos" ] && [ "$(head -n 1 "$here/smoke-${ck%%=*}.pas")" = '{ %NEEDLIBC }' ]; then
      continue
    fi
    [ "$l" = ok ] && check_row "${ck%%=*}"
  done
done

# with --emulators, the host's own target in a check's SMOKE_<NAME> must have its row, even when its units or its
# hello world were missing
ht="$hostcpu-$hostos"
for ck in ${checks[@]+"${checks[@]}"}; do
  n=${ck%%=*}
  if [ $emu = 1 ] && case ",${ck#*=}," in *",$ht,"*) true ;; *) false ;; esac &&
     { [ -z "$only" ] || case ",$only," in *",$ht,"*) true ;; *) false ;; esac; } &&
     ! grep -q "^$ht:$n	" "$out/smoke.tsv"; then
    printf '%s\t-\t-\tFAIL\t%s\n' "$ht:$n" "not run: no hello world of the host's own target linked" >> "$out/smoke.tsv"
    printf '%-24s compile=%-4s link=%-9s run=%-11s %s\n' "$ht:$n" - - FAIL "not run: no hello world of the host's own target linked" >&2
  fi
done

# threadvars in a program and in a library it loads, on the host itself (Linux; threads need libc); --targets
# selects it by its row name, <host>:threads
tv="$hostcpu-$hostos:threads"
if [ "$hostos" = linux ] && { [ -z "$only" ] || case ",$only," in *",$tv,"*) true ;; *) false ;; esac; }; then
  d=$out/threads; rm -rf "$d"; mkdir -p "$d"
  cat > "$d/tvlib.pas" <<'PAS'
library tvlib;
{$mode objfpc}
uses SysUtils;
threadvar Counter: Integer;
function Bump(N: Integer): Integer; cdecl;
var I: Integer;
begin
  for I := 1 to N do Inc(Counter);
  try raise Exception.Create('x'); except on E: Exception do Inc(Counter); end;
  Result := Counter;
end;
function SectionThreadvars: Integer; cdecl;
begin
  Result := {$ifdef FPC_SECTION_THREADVARS}1{$else}0{$endif};
end;
exports Bump, SectionThreadvars;
end.
PAS
  cat > "$d/tvprog.pas" <<'PAS'
program tvprog;
{$mode objfpc}
uses cthreads, SysUtils, Classes, dynlibs;
type
  TBump = function(N: Integer): Integer; cdecl;
  TFlag = function: Integer; cdecl;
  TWorker = class(TThread)
    Own, Lib: Integer;
    procedure Execute; override;
  end;
threadvar Counter: Integer;
var Bump: TBump; Flag: TFlag; H: TLibHandle; W: TWorker; M1, M2: Integer; Ok: Boolean;
procedure TWorker.Execute;
var I: Integer;
begin
  for I := 1 to 1000 do Inc(Counter);
  try raise Exception.Create('x'); except on E: Exception do Inc(Counter); end;
  Own := Counter;
  Lib := Bump(1000);
end;
begin
  Counter := 5;
  H := LoadLibrary('./libtvlib.so');
  if H = NilHandle then begin WriteLn('threads FAIL: ', GetLoadErrorStr); Halt(1); end;
  Bump := TBump(GetProcAddress(H, 'Bump'));
  Flag := TFlag(GetProcAddress(H, 'SectionThreadvars'));
  M1 := Bump(10); M2 := Bump(10);
  W := TWorker.Create(False); W.WaitFor;
  { a library's threadvars are per thread only where the RTL keeps them in TLS sections }
  Ok := (Counter = 5) and (W.Own = 1001) and (M1 = 11) and (M2 = 22) and ((Flag() = 0) or (W.Lib = 1001));
  if Ok then Write('threads ok') else Write('threads FAIL');
  WriteLn(': program ', Counter, '/', W.Own, ', library ', M1, '/', M2, '/', W.Lib,
    ', section threadvars ', {$ifdef FPC_SECTION_THREADVARS}'yes'{$else}'no'{$endif}, '/',
    BoolToStr(Flag() = 1, 'yes', 'no'));
  if not Ok then Halt(1);
end.
PAS
  t=$tv; l=-; r=-; detail=
  if (cd "$d" && $fpc tvlib.pas > lib.log 2>&1 && $fpc tvprog.pas > prog.log 2>&1); then
    c=ok; l=ok
    if txt=$(cd "$d" && limit 120 ./tvprog 2>&1) && echo "$txt" | grep -q "threads ok"; then r=ok; else r=FAIL; fi
    detail=$(echo "$txt" | tail -n 1 | cut -c1-120)
  else
    c=FAIL; detail=$(cat "$d/lib.log" "$d/prog.log" 2>/dev/null | grep -m1 -iE 'error|fatal' | cut -c1-120)
  fi
  printf '%s\t%s\t%s\t%s\t%s\n' "$t" "$c" "$l" "$r" "$detail" >> "$out/smoke.tsv"
  printf '%-24s compile=%-4s link=%-9s run=%-11s %s\n' "$t" "$c" "$l" "$r" "$detail" >&2
fi

# the build's own fpcres, with another one first on PATH, on the host itself, through the front-end (the build's
# driver run by its path) and through fpc -V<version> (ROOT/bin/ppc<cpu>-<version>): a compiler looks for fpcres in
# -FD, then its own directory, then on PATH, and install.sh links bin/fpcres into lib/fpc/<version>/; --targets
# selects it by its row name, <host>:fpcres
fr="$hostcpu-$hostos:fpcres"
if [ -z "$only" ] || case ",$only," in *",$fr,"*) true ;; *) false ;; esac; then
  d=$out/fpcres; rm -rf "$d"; mkdir -p "$d/impostor"
  printf '#!/bin/sh\necho "impostor fpcres on PATH: $*" >&2\nexit 1\n' > "$d/impostor/fpcres"; chmod +x "$d/impostor/fpcres"
  # greeting.res, a compiled resource file (3.2.x compiles no .rc without windres): the empty entry every .res
  # starts with, then RCDATA "GREETING" holding "fpcres ok\n". Each entry: data size, header size, type, name,
  # data version, memory flags, language, version, characteristics, then the data, padded to 4 bytes.
  {
    printf '\x00\x00\x00\x00\x20\x00\x00\x00\xff\xff\x00\x00\xff\xff\x00\x00'
    printf '\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00'
    printf '\x0a\x00\x00\x00\x30\x00\x00\x00\xff\xff\x0a\x00'
    printf 'G\x00R\x00E\x00E\x00T\x00I\x00N\x00G\x00\x00\x00\x00\x00'
    printf '\x00\x00\x00\x00\x30\x00\x09\x04\x00\x00\x00\x00\x00\x00\x00\x00'
    printf 'fpcres ok\n\x00\x00'
  } > "$d/greeting.res"
  cat > "$d/res.pas" <<'PAS'
program res;
{$mode objfpc}
{$R greeting.res}
uses Classes;
var S: TResourceStream; T: string;
begin
  S := TResourceStream.Create(HINSTANCE, 'GREETING', RT_RCDATA);
  SetLength(T, S.Size); S.ReadBuffer(T[1], S.Size); S.Free;
  Write(T);
end.
PAS
  t=$fr; c=ok; l=ok; r=ok; detail=
  ways=(fe); case $fpc in */fpc-[0-9]*) ways+=(v) ;; esac
  for w in "${ways[@]}"; do
    mkdir -p "$d/$w"; cp "$d/res.pas" "$d/greeting.res" "$d/$w/"
    # $fpc is a command and its options: split it on purpose
    # shellcheck disable=SC2206
    if [ "$w" = fe ]; then how=$fpc; built=(env PATH="$d/impostor:$PATH" $fpc res.pas)
    else how="fpc -V$ver"; built=(env PATH="$d/impostor:$(dirname "$fpc"):$PATH" "$tree/bin/fpc" -V"$ver" res.pas); fi
    if ! (cd "$d/$w" && "${built[@]}" > res.log 2>&1); then
      c=FAIL; l=-; r=-; detail="$how: $(grep -m1 -iE 'impostor|error|fatal' "$d/$w/res.log" | cut -c1-120)"; break
    fi
    if ! { txt=$(cd "$d/$w" && limit 120 ./res 2>&1) && echo "$txt" | grep -q "fpcres ok"; }; then
      r=FAIL; detail="$how: $(echo "$txt" | tail -n 1 | cut -c1-120)"; break
    fi
    detail="fpcres ok (${ways[*]})"
  done
  printf '%s\t%s\t%s\t%s\t%s\n' "$t" "$c" "$l" "$r" "$detail" >> "$out/smoke.tsv"
  printf '%-24s compile=%-4s link=%-9s run=%-11s %s\n' "$t" "$c" "$l" "$r" "$detail" >&2
fi

# a unit and a program built into a directory whose name holds a single quote and a space, on the host itself: the
# compiler quotes such a path for /bin/sh when it pipes its output to the assembler (-ap), when it calls the assembler
# and the linker, and in the ppas.sh that -s writes, which is run here from the output directory. A host gets the row
# only where the build's toolchain.conf lists it in SMOKE_QUOTEDPATH (3.3.1 from patch 0165, 3.2.4 from patch 0005);
# --targets selects it by its row name, <host>:quotedpath
qp="$hostcpu-$hostos:quotedpath"
qphosts=$(sed -n 's/^SMOKE_QUOTEDPATH=//p' "$tree/share/fpc-toolchain/toolchain.conf" 2>/dev/null)
if case ",$qphosts," in *",$hostcpu-$hostos,"*) true ;; *) false ;; esac &&
   { [ -z "$only" ] || case ",$only," in *",$qp,"*) true ;; *) false ;; esac; }; then
  d=$out/quotedpath; rm -rf "$d"; mkdir -p "$d"
  t=$qp; c=ok; l=ok; r=ok; detail=
  ways=(default ap s)
  for w in "${ways[@]}"; do
    q="$d/$w/it's quoted"; mkdir -p "$q/out"
    cat > "$q/qpunit.pas" <<'PAS'
unit qpunit;
interface
function Greeting: string;
implementation
function Greeting: string;
begin
  Greeting := 'quotedpath ok';
end;
end.
PAS
    cat > "$q/qp.pas" <<'PAS'
program qp;
uses qpunit;
begin
  WriteLn(Greeting);
end.
PAS
    case $w in default) wo=() ;; ap) wo=(-ap) ;; s) wo=(-s) ;; esac
    # $fpc is a command and its options: split it on purpose
    # shellcheck disable=SC2086
    if ! (cd "$q" && limit 300 $fpc ${wo[@]+"${wo[@]}"} -FU"$q/out" -FE"$q/out" qp.pas > build.log 2>&1); then
      c=FAIL; l=-; r=-; detail="$w: $(grep -m1 -iE 'error|fatal|quoted|syntax' "$q/build.log" | cut -c1-120)"; break
    fi
    if [ "$w" = s ] && ! (cd "$q/out" && limit 300 sh ./ppas.sh > ppas.log 2>&1); then
      l=FAIL; r=-; detail="$w: ppas.sh: $(grep -m1 -iE 'error|fatal|syntax|unterminated|t create' "$q/out/ppas.log" | cut -c1-120)"; break
    fi
    if ! { txt=$(cd "$q/out" && limit 120 ./qp 2>&1) && grep -q "quotedpath ok" <<< "$txt"; }; then
      r=FAIL; detail="$w: $(echo "$txt" | tail -n 1 | cut -c1-120)"; break
    fi
    detail="quotedpath ok (${ways[*]})"
  done
  printf '%s\t%s\t%s\t%s\t%s\n' "$t" "$c" "$l" "$r" "$detail" >> "$out/smoke.tsv"
  printf '%-24s compile=%-4s link=%-9s run=%-11s %s\n' "$t" "$c" "$l" "$r" "$detail" >&2
fi

# repeatable x86 code generation (patch 0201, issue #97): the compiler must write the same object file wherever its own
# memory lies. An operand holds a register number or a pointer to a memory reference in the same bytes, so a peephole
# rule that reads the number without asking which of the two it is takes a reference at an unlucky address for a
# register: one at $xx01040000 or $xx01050000 for %eax or %rax, for example. probe.pas runs the compiler with the
# memory it asks the kernel for placed around such addresses. Some rules take only a reference that begins exactly there
# for a register, so each target's unit is compiled at 16 page offsets. That tries many addresses, not all; without the
# patch, 7 or 10 of a target's 16 object files differed. The program is linked with the unmoved compiler's object file,
# which all the others equal, and run once. Runs on the hosts listed in SMOKE_REPEATABLE, and fails where ptrace is
# refused; --targets selects it by its row name, <host>:repeatable.
rp="$hostcpu-$hostos:repeatable"
rphosts=$(sed -n 's/^SMOKE_REPEATABLE=//p' "$tree/share/fpc-toolchain/toolchain.conf" 2>/dev/null)
if case ",$rphosts," in *",$hostcpu-$hostos,"*) true ;; *) false ;; esac &&
   { [ -z "$only" ] || case ",$only," in *",$rp,"*) true ;; *) false ;; esac; }; then
  d=$out/repeatable; rm -rf "$d"; mkdir -p "$d/src"
  cat > "$d/probe.pas" <<'PAS'
program probe;
{ probe OFFSET COMMAND ARGS...: runs the command under ptrace and asks the kernel to place each of its anonymous
  mappings at $n01xx0000 + OFFSET. Exits as the command does, with 125 when tracing is refused and 123 when no mapping
  was placed. }
{$mode objfpc}
uses
  BaseUnix, Linux, SysUtils, Syscall, Unix;

type
  TUserRegsStruct = record
    r15, r14, r13, r12, rbp, rbx, r11, r10: QWord;
    r9, r8, rax, rcx, rdx, rsi, rdi, orig_rax: QWord;
    rip, cs, eflags, rsp, ss, fs_base, gs_base: QWord;
    ds, es, fs, gs: QWord;
  end;

const
  PTRACE_TRACEME        = 0;
  PTRACE_GETREGS        = 12;
  PTRACE_SETREGS        = 13;
  PTRACE_SYSCALL        = 24;
  PTRACE_SETOPTIONS     = $4200;
  PTRACE_O_TRACESYSGOOD = 1;
  SYS_MMAP_NR           = 9;
  MAP_FIXED_FLAG        = $10;

var
  Pid: TPid;
  Status: cInt;
  Regs: TUserRegsStruct;
  InSyscall: Boolean;
  NextHint, Hint, Offset: QWord;
  Placed: Integer;
  Args: array of AnsiString;
  Argv: array of PChar;
  I, Sig: Integer;

procedure Stop(Code: Integer; const Msg: string);
begin
  WriteLn(StdErr, 'Error: probe: ', Msg);
  if Pid > 0 then
    fpKill(Pid, SIGKILL);
  Halt(Code);
end;

function Trace(Request: TSysParam; Data: Pointer): TSysResult;
begin
  Result := do_syscall(syscall_nr_ptrace, Request, Pid, 0, TSysParam(Data));
end;

begin
  if ParamCount < 2 then
    Halt(125);
  Offset := StrToInt(ParamStr(1));
  SetLength(Args, ParamCount - 1);
  SetLength(Argv, ParamCount);
  for I := 2 to ParamCount do
  begin
    Args[I - 2] := ParamStr(I);
    Argv[I - 2] := PChar(Args[I - 2]);
  end;
  Argv[ParamCount - 1] := nil;

  Pid := fpFork;
  if Pid < 0 then
    Halt(125);
  if Pid = 0 then
  begin
    if do_syscall(syscall_nr_ptrace, PTRACE_TRACEME, 0, 0, 0) < 0 then
      fpExit(125);
    fpKill(fpGetPid, SIGSTOP);
    fpExecVE(Argv[0], PPChar(@Argv[0]), envp);
    fpExit(127);
  end;

  if (fpWaitPid(Pid, @Status, 0) < 0) or not wifstopped(Status) or
     (Trace(PTRACE_SETOPTIONS, Pointer(PTRACE_O_TRACESYSGOOD)) < 0) then
    Stop(125, 'ptrace is refused here');
  InSyscall := False;
  NextHint := QWord($101000000) + Offset;
  Hint := 0;
  Placed := 0;
  Sig := 0;

  while True do
  begin
    if (Trace(PTRACE_SYSCALL, Pointer(PtrInt(Sig))) < 0) or (fpWaitPid(Pid, @Status, 0) < 0) then
      Stop(125, 'lost the traced process');
    Sig := 0;
    if wifsignaled(Status) then
      Halt(128 + wtermsig(Status));
    if wifexited(Status) then
    begin
      if (wexitstatus(Status) = 0) and (Placed = 0) then
      begin
        WriteLn(StdErr, 'Error: probe: the kernel placed no mapping where it was asked to');
        Halt(123);
      end;
      Halt(wexitstatus(Status));
    end;
    if not wifstopped(Status) then
      Continue;
    if wstopsig(Status) = (SIGTRAP or $80) then
    begin
      InSyscall := not InSyscall;
      if Trace(PTRACE_GETREGS, @Regs) < 0 then
        Stop(125, 'cannot read registers');
      if not InSyscall then
      begin
        if (Hint <> 0) and (Regs.rax = Hint) then
          Inc(Placed);
        Hint := 0;
      end
      else if (Regs.orig_rax = SYS_MMAP_NR) and (Regs.rdi = 0) and
        ((Regs.r10 and MAP_FIXED_FLAG) = 0) and (Regs.r8 = QWord(-1)) then
      begin
        Hint := NextHint;
        Regs.rdi := Hint;
        { the next one 64 KiB or more further, and past 16 MiB at the same place in the next 4 GiB }
        Inc(NextHint, (Regs.rsi + $FFFF) and not QWord($FFFF));
        if (NextHint and QWord($FF000000)) <> QWord($01000000) then
          NextHint := (((NextHint shr 32) + 1) shl 32) + QWord($01000000) + Offset;
        if Trace(PTRACE_SETREGS, @Regs) < 0 then
          Stop(125, 'cannot write registers');
      end;
    end
    { the stop after exec is not a signal of the program's own }
    else if wstopsig(Status) <> SIGTRAP then
      Sig := wstopsig(Status);
  end;
end.
PAS
  {
    cat <<'PAS'
unit repunit;
{$mode objfpc}
interface
type
  PObj = ^TObj;
  TObj = record
    Pad: array[0..15] of LongWord;
  end;
procedure FillRealms(O: PObj; var OutArr: array of LongInt);
procedure CountUp(P: PPtrInt; N: PtrInt);
implementation
procedure FillRealms(O: PObj; var OutArr: array of LongInt);
begin
PAS
    i=0
    while [ "$i" -lt 1500 ]; do
      printf '  OutArr[%d] := LongInt((O^.Pad[%d] shr 24) and $7F);\n' "$i" "$((i % 16))"
      i=$((i + 1))
    done
    printf 'end;\nprocedure CountUp(P: PPtrInt; N: PtrInt);\nbegin\n'
    i=0
    while [ "$i" -lt 1500 ]; do
      printf '  Inc(N);\n  Inc(P[N], %d);\n  Dec(N, 2);\n  Dec(P[N], %d);\n  Inc(N);\n' "$((i % 7 + 2))" "$((i % 5 + 2))"
      i=$((i + 1))
    done
    printf 'end;\nend.\n'
  } > "$d/src/repunit.pas"
  cat > "$d/repprog.pas" <<'PAS'
program repprog;
{$mode objfpc}
uses repunit;
var
  O: TObj;
  OutArr: array[0..1499] of LongInt;
  Counts: array[0..2] of PtrInt;
  I: Integer;
begin
  FillChar(O, SizeOf(O), 0);
  { neighbouring sites read different values }
  for I := 0 to High(O.Pad) do
    O.Pad[I] := LongWord($80 + I * 5 + 1) shl 24;
  FillRealms(@O, OutArr);
  for I := 0 to High(OutArr) do
    if OutArr[I] <> (I mod 16) * 5 + 1 then
    begin
      WriteLn('repeatable FAIL at ', I, ': got ', OutArr[I]);
      Halt(1);
    end;
  FillChar(Counts, SizeOf(Counts), 0);
  CountUp(@Counts, 1);
  { 1,500 sites: 214 times 2..8 and 2 + 3, 300 times 2..6 }
  if (Counts[2] <> 214 * 35 + 5) or (Counts[1] <> 0) or (Counts[0] <> -300 * 20) then
  begin
    WriteLn('repeatable FAIL: counts ', Counts[0], ' ', Counts[1], ' ', Counts[2]);
    Halt(1);
  end;
  WriteLn('repeatable ok');
end.
PAS
  t=$rp; c=ok; l=ok; r=ok; detail=; checked=()
  # $fpc is a command and its options: split it on purpose
  # shellcheck disable=SC2086
  if ! (cd "$d" && limit 300 $fpc -O2 -FU"$d" -FE"$d" probe.pas > probe.log 2>&1); then
    c=FAIL; l=-; r=-; detail="probe: $(grep -m1 -iE 'error|fatal' "$d/probe.log" | cut -c1-120)"
  else
    for rt in x86_64-linux x86_64-win64 i386-win32; do
      [ -d "$units/$rt/rtl" ] || continue
      rcpu=${rt%-*}; ros=${rt#*-}
      case $rt in
        # -O1 and -O4 take different rules; one target is enough for the first
        i386-win32) ropts=(-O1) ;;
        *) ropts=(-O4) ;;
      esac
      # shellcheck disable=SC2086
      rppc=$($fpc -P"$rcpu" -T"$ros" -PB 2>/dev/null)
      if [ -z "$rppc" ] || [ ! -x "$rppc" ]; then
        c=FAIL; l=-; r=-; detail="$rt: compiler not found"; break
      fi
      mkdir -p "$d/$rt/normal" "$d/$rt/placed"
      if ! (cd "$d" && limit 300 "$rppc" -n -T"$ros" "${ropts[@]}" -Fu"$units/$rt/rtl" -FU"$d/$rt/normal" src/repunit.pas > "$d/$rt/normal.log" 2>&1); then
        c=FAIL; l=-; r=-; detail="$rt normal: $(grep -m1 -iE 'error|fatal' "$d/$rt/normal.log" | cut -c1-120)"; break
      fi
      off=0
      while [ "$off" -lt 65536 ]; do
        rc=0
        (cd "$d" && limit 300 "$d/probe" "$off" "$rppc" -n -T"$ros" "${ropts[@]}" -Fu"$units/$rt/rtl" -FU"$d/$rt/placed" src/repunit.pas > "$d/$rt/placed.log" 2>&1) || rc=$?
        if [ "$rc" -ne 0 ]; then
          c=FAIL; l=-; r=-; detail="$rt placed: exit $rc: $(grep -m1 -iE 'error|fatal' "$d/$rt/placed.log" | cut -c1-120)"; break 2
        fi
        if ! cmp -s "$d/$rt/normal/repunit.o" "$d/$rt/placed/repunit.o"; then
          r=FAIL; detail="$rt: another object file with the compiler's memory at 0x101000000 + $off"; break 2
        fi
        off=$((off + 4096))
      done
      checked+=("$rt")
    done
    if [ "$c" = ok ] && [ "$r" = ok ]; then
      # $fpc is a command and its options: split it on purpose
      # shellcheck disable=SC2086
      if ! (cd "$d" && limit 300 $fpc -O4 -Fu"$d/$hostcpu-$hostos/normal" -FU"$d" -FE"$d" repprog.pas > repprog.log 2>&1); then
        l=FAIL; r=-; detail="repprog: $(grep -m1 -iE 'error|fatal' "$d/repprog.log" | cut -c1-120)"
      elif ! { txt=$(cd "$d" && limit 120 ./repprog 2>&1) && grep -q "repeatable ok" <<< "$txt"; }; then
        r=FAIL; detail="repprog: $(echo "$txt" | tail -n 1 | cut -c1-120)"
      else
        detail="repeatable ok (${checked[*]})"
      fi
    fi
  fi
  printf '%s\t%s\t%s\t%s\t%s\n' "$t" "$c" "$l" "$r" "$detail" >> "$out/smoke.tsv"
  printf '%-24s compile=%-4s link=%-9s run=%-11s %s\n' "$t" "$c" "$l" "$r" "$detail" >&2
fi

# a shared library in a host that is not a Pascal program (patches 0204-0222, 0297, 0320 and 0410, issues
# #117-#119, #129, #155, #189 and #287):
# smoke-library/host.c, built with the host's C compiler, loads, calls and unloads smoke-library/smokelib.pas, also
# from threads of its own, and checks what its first lines list. The library is built with -O1, with -O2, with -O2 and
# stack checking, with -O4 and line information and, on Linux, with -O4 and the GNU assembler, and with -s, which leaves
# the link to a script. Runs on the hosts listed in SMOKE_LIBRARY, and fails where there is no C compiler; --targets
# selects it by its row name, <host>:library.
lr="$hostcpu-$hostos:library"
lrhosts=$(sed -n 's/^SMOKE_LIBRARY=//p' "$tree/share/fpc-toolchain/toolchain.conf" 2>/dev/null)
if case ",$lrhosts," in *",$hostcpu-$hostos,"*) true ;; *) false ;; esac &&
   { [ -z "$only" ] || case ",$only," in *",$lr,"*) true ;; *) false ;; esac; }; then
  d=$out/library; rm -rf "$d"; mkdir -p "$d"
  cp "$here"/smoke-library/* "$d/"
  t=$lr; c=ok; l=ok; r=ok; detail=
  cc=$(command -v cc || command -v clang || command -v gcc || true)
  if [ -z "$cc" ]; then
    c=FAIL; l=-; r=-; detail='no C compiler for host.c'
  elif ! (cd "$d" && { [ "$hostos" != linux ] || "$cc" -O2 -fPIC -c smokectls.c > host.log 2>&1; } &&
            "$cc" -O1 -o host host.c -lpthread $([ "$hostos" = linux ] && echo -ldl -rdynamic) >> host.log 2>&1); then
    c=FAIL; l=-; r=-; detail="host.c: $(grep -m1 error "$d/host.log" | cut -c1-120)"
  else
    ways='O1 O2 O2stack O4lines'; [ "$hostos" != linux ] || ways+=' O4gas O2script'
    for w in $ways; do
      case $w in O1) wo=(-O1) ;; O2) wo=(-O2) ;; O2stack) wo=(-O2 -Ct) ;; O4lines) wo=(-O4 -g -gl) ;;
        O4gas) wo=(-O4 -Aas) ;; O2script) wo=(-O2 -s) ;; esac
      mkdir -p "$d/$w"
      # $fpc is a command and its options: split it on purpose
      # shellcheck disable=SC2086
      if ! (cd "$d" && limit 300 $fpc "${wo[@]}" -FU"$d/$w" -FE"$d/$w" smokelib.pas > "$w.log" 2>&1 &&
            { [ "$w" != O2script ] || { cp smokectls.o "$w/" && cd "$w" && sh ./ppas.sh >> "../$w.log" 2>&1; }; }); then
        c=FAIL; l=-; r=-; detail="$w: $(grep -m1 -iE 'error|fatal' "$d/$w.log" | cut -c1-120)"; break
      fi
      lib=$(ls "$d/$w/libsmokelib.so" "$d/$w/libsmokelib.dylib" 2>/dev/null | head -n 1)
      if ! { txt=$(limit 120 "$d/host" "$lib" 2>&1) && grep -q "library ok" <<< "$txt"; }; then
        r=FAIL; detail="$w: $(echo "$txt" | tail -n 1 | cut -c1-200)"; break
      fi
      detail="library ok ($ways)"
    done
    if [ "$r" = ok ] && [ "$hostcpu-$hostos" = x86_64-linux ]; then
      # a library that exports a thread variable leaves them all to the C library, however it is linked
      for w in export exportscript; do
        wo=(); [ "$w" = export ] || wo=(-s)
        mkdir -p "$d/$w"
        # shellcheck disable=SC2086
        if ! (cd "$d" && limit 300 $fpc -O2 "${wo[@]}" -FU"$d/$w" -FE"$d/$w" smokeexport.pas && cd "$w" &&
              { [ "$w" = export ] || sh ./ppas.sh; } &&
              "$cc" -o export ../export.c -L. -lsmokeexport -lpthread -Wl,-rpath,"$d/$w" &&
              limit 120 ./export) > "$d/$w.log" 2>&1 ||
           ! grep -q 'Warning: .*exports a thread variable' "$d/$w.log" || ! grep -q '^export ok' "$d/$w.log"; then
          r=FAIL; detail="$w: $(tail -n 1 "$d/$w.log" | cut -c1-120)"; break
        fi
      done
      # what a debugger finds the caller of a thread's first use with
      LC_ALL=C objdump -d "$d/O4lines/libsmokelib.so" > "$d/code.txt" 2>&1
      LC_ALL=C readelf --debug-dump=frames-interp -W "$d/O4lines/libsmokelib.so" > "$d/frames.txt" 2> /dev/null
      txt=$(awk -f "$d/frames.awk" "$d/code.txt" "$d/frames.txt") || { r=FAIL; detail="frame information: $txt"; }
    fi
  fi
  printf '%s\t%s\t%s\t%s\t%s\n' "$t" "$c" "$l" "$r" "$detail" >> "$out/smoke.tsv"
  printf '%-24s compile=%-4s link=%-9s run=%-11s %s\n' "$t" "$c" "$l" "$r" "$detail" >&2
fi

# the files of GCC that a library is linked with (issue #219): smoke-libexit/host.c, built with the host's C compiler,
# loads and unloads smoke-libexit/libexit.pas, whose handler for C's atexit has to run then. The library is linked by
# the compiler and with -s by a script, but first with a crtbegin.o like the one of GCC 7.5 (smoke-libexit/crtbegin.s) in
# front on the library path. That file is for programs and would give the library text relocations, so the compiler must not take
# it. The row does not look for text relocations with 3.2.4, whose RTL has them on aarch64 anyway. Runs on the hosts
# listed in SMOKE_LIBEXIT, and fails where there is no C compiler; --targets selects it by its row name,
# <host>:libexit.
le="$hostcpu-$hostos:libexit"
lehosts=$(sed -n 's/^SMOKE_LIBEXIT=//p' "$tree/share/fpc-toolchain/toolchain.conf" 2>/dev/null)
if case ",$lehosts," in *",$hostcpu-$hostos,"*) true ;; *) false ;; esac &&
   { [ -z "$only" ] || case ",$only," in *",$le,"*) true ;; *) false ;; esac; }; then
  d=$out/libexit; rm -rf "$d"; mkdir -p "$d/gcc7"
  cp "$here"/smoke-libexit/* "$d/"
  t=$le; c=ok; l=ok; r=ok; detail=
  cc=$(command -v cc || command -v clang || command -v gcc || true)
  if [ -z "$cc" ]; then
    c=FAIL; l=-; r=-; detail='no C compiler for host.c'
  elif ! (cd "$d" && "$cc" -c -o gcc7/crtbegin.o crtbegin.s && "$cc" -O1 -o host host.c -ldl) > "$d/host.log" 2>&1; then
    c=FAIL; l=-; r=-; detail="host.c: $(grep -m1 -i error "$d/host.log" | cut -c1-120)"
  else
    for w in gcc7 plain script; do
      case $w in plain) wo=() ;; script) wo=(-s) ;; gcc7) wo=("-Fl$d/gcc7") ;; esac
      mkdir -p "$d/$w"
      # shellcheck disable=SC2086
      if ! (cd "$d" && limit 300 $fpc -O2 ${wo[@]+"${wo[@]}"} -FU"$d/$w" -FE"$d/$w" libexit.pas > "$w.log" 2>&1 &&
            { [ "$w" != script ] || { cd "$w" && sh ./ppas.sh >> "../$w.log" 2>&1; }; }); then
        c=FAIL; l=-; r=-; detail="$w: $(grep -m1 -iE 'error|fatal' "$d/$w.log" | cut -c1-120)"; break
      fi
      ho=(); [ "$ver" = 3.2.4 ] || ho=(notextrel)
      if ! { txt=$(limit 120 "$d/host" "$d/$w/liblibexit.so" ${ho[@]+"${ho[@]}"} 2>&1) &&
             grep -q "libexit ok" <<< "$txt"; }; then
        r=FAIL; detail="$w: $(echo "$txt" | tail -n 1 | cut -c1-120)"; break
      fi
      detail='libexit ok (gcc7 plain script)'
    done
  fi
  printf '%s\t%s\t%s\t%s\t%s\n' "$t" "$c" "$l" "$r" "$detail" >> "$out/smoke.tsv"
  printf '%-24s compile=%-4s link=%-9s run=%-11s %s\n' "$t" "$c" "$l" "$r" "$detail" >&2
fi

# the thread variables of a library for 32-bit ARM Linux: smoke-tlslib/tlshost.pas loads smoke-tlslib/tlslib.pas under
# QEMU and calls it in two threads. The library is built without and with -Cg, and when SMOKE_THUMB lists the target
# also as Thumb code, for a processor before Thumb-2 and for one with it. With -Cg, the code must not have absolute
# addresses (readelf looks for them). All need the C library of the target and GCC's libgcc_s, which the C library loads
# as a thread ends (Ubuntu's packages libc6-dev-armel-cross and libgcc-s1-armel-cross). Runs with --emulators on Linux
# hosts that have the target's units when the build lists it in SMOKE_TLSLIB, and fails without these packages or QEMU;
# --targets selects it by its row name, arm-linux:tlslib.
tl=arm-linux:tlslib
tltargets=$(sed -n 's/^SMOKE_TLSLIB=//p' "$tree/share/fpc-toolchain/toolchain.conf" 2>/dev/null)
tlforms='plain pic'
case ",$(sed -n 's/^SMOKE_THUMB=//p' "$tree/share/fpc-toolchain/toolchain.conf" 2>/dev/null)," in
  *,arm-linux,*) tlforms="$tlforms thumb thumbpic thumb2 thumb2pic" ;;
esac
if [ $emu = 1 ] && [ "$hostos" = linux ] && [ -d "$units/arm-linux" ] &&
   case ",$tltargets," in *,arm-linux,*) true ;; *) false ;; esac &&
   { [ -z "$only" ] || case ",$only," in *",$tl,"*) true ;; *) false ;; esac; }; then
  d=$out/tlslib; rm -rf "$d"; mkdir -p "$d"
  cp "$here"/smoke-tlslib/* "$here"/smoke-tlspic/* "$d/"
  c=ok; l=ok; r=ok; detail=; sys=/usr/arm-linux-gnueabi
  q=$(command -v qemu-arm-static || command -v qemu-arm || true)
  if [ -z "$q" ] || [ ! -e "$sys/lib/crt1.o" ] || [ ! -e "$sys/lib/libgcc_s.so.1" ]; then
    c=-; l=-; r=FAIL; detail="needs qemu-arm and $sys/lib (libc6-dev-armel-cross, libgcc-s1-armel-cross)"
  else
    for w in $tlforms; do
      wo=()
      case $w in *pic) wo=(-Cg) ;; esac
      case $w in thumb2*) wo+=(-CpARMV7A -CIthumb) ;; thumb*) wo+=(-CpARMV5TE -CIthumb) ;; esac
      mkdir -p "$d/$w"
      # shellcheck disable=SC2086
      for s in tlslib tlshost; do
        (cd "$d" && limit 300 $fpc -Parm -Tlinux -O2 ${wo[@]+"${wo[@]}"} "-XR$sys" "-Fl$sys/lib" \
          -FU"$d/$w" -FE"$d/$w" $s.pas \
          > "$w-$s.log" 2>&1) || { c=FAIL; break; }
      done
      if [ $c = FAIL ]; then
        l=-; r=-; detail="$w: $(grep -m1 -iE 'error|fatal' "$d/$w-$s.log" | cut -c1-120)"; break
      fi
      if ! { txt=$(limit 120 "$q" -L "$sys" "$d/$w/tlshost" "$d/$w/libtlslib.so" 2>&1) &&
             grep -q "tlslib ok" <<< "$txt"; }; then
        r=FAIL; detail="$w: $(head -n 1 <<< "$txt" | cut -c1-120)"; break
      fi
      case $w in *pic)
        if ! LC_ALL=C readelf -rW "$d/$w/tlslib.o" > "$d/$w.relocs" 2>&1; then
          r=FAIL; detail="$w: readelf: $(head -n 1 "$d/$w.relocs" | cut -c1-100)"; break
        fi
        txt=$(awk '/^Relocation section/ { s = $3 } s ~ /rel\.text/ && $3 == "R_ARM_ABS32" { print $5; exit }' "$d/$w.relocs")
        if [ -n "$txt" ]; then r=FAIL; detail="$w: the code has the absolute address of $txt" ; break; fi ;;
      esac
      detail="tlslib ok ($tlforms)"
    done
  fi
  printf '%s\t%s\t%s\t%s\t%s\n' "$tl" "$c" "$l" "$r" "$detail" >> "$out/smoke.tsv"
  printf '%-24s compile=%-4s link=%-9s run=%-11s %s\n' "$tl" "$c" "$l" "$r" "$detail" >&2
fi

# the end of a program for 32-bit ARM Linux that links the C library (issue #283): smoke-cexit.pas, which the loop above
# builds only for the host's own Linux target. Needs QEMU and the C library of the target, as the row before. Runs with
# --emulators on Linux hosts that have the target's units when the build lists it in SMOKE_CEXIT; --targets selects it
# by its row name, arm-linux:cexit.
cx=arm-linux:cexit
cxtargets=$(sed -n 's/^SMOKE_CEXIT=//p' "$tree/share/fpc-toolchain/toolchain.conf" 2>/dev/null)
if [ $emu = 1 ] && [ "$hostos" = linux ] && [ -d "$units/arm-linux" ] &&
   case ",$cxtargets," in *,arm-linux,*) true ;; *) false ;; esac &&
   { [ -z "$only" ] || case ",$only," in *",$cx,"*) true ;; *) false ;; esac; }; then
  d=$out/cexit; rm -rf "$d"; mkdir -p "$d"; cp "$here/smoke-cexit.pas" "$d/cexit.pas"
  c=ok; l=ok; r=ok; detail='cexit ok'; sys=/usr/arm-linux-gnueabi
  q=$(command -v qemu-arm-static || command -v qemu-arm || true)
  if [ -z "$q" ] || [ ! -e "$sys/lib/crt1.o" ]; then
    c=-; l=-; r=FAIL; detail="needs qemu-arm and $sys/lib (libc6-dev-armel-cross)"
  elif ! (cd "$d" && limit 300 $fpc -Parm -Tlinux -O2 "-XR$sys" "-Fl$sys/lib" cexit.pas > cexit.log 2>&1); then
    c=FAIL; l=-; r=-; detail=$(grep -m1 -iE 'error|fatal' "$d/cexit.log" | cut -c1-120)
  else
    txt=$(limit 120 "$q" -L "$sys" "$d/cexit" 2>&1); x=$?
    if [ $x != 0 ] || ! grep -q 'cexit ok' <<< "$txt"; then
      r=FAIL; detail="exit $x, output: $(head -n 1 <<< "$txt" | cut -c1-90)"
    fi
  fi
  printf '%s\t%s\t%s\t%s\t%s\n' "$cx" "$c" "$l" "$r" "$detail" >> "$out/smoke.tsv"
  printf '%-24s compile=%-4s link=%-9s run=%-11s %s\n' "$cx" "$c" "$l" "$r" "$detail" >&2
fi

# the start and the end of a library for RISC-V and LoongArch Linux (issue #288): smoke-libinit/inithost.pas loads
# smoke-libinit/initlib.pas and ends through the C library, once without and once with unloading the library. The
# library's initialization and finalization have to run once each, and the library must not have the entries DT_INIT and
# DT_FINI, which musl calls in addition. Needs QEMU, readelf and the C library of the target (Ubuntu's packages
# libc6-dev-riscv64-cross and libc6-dev-loong64-cross). Runs with --emulators on Linux hosts that have the target's
# units when the build lists it in SMOKE_LIBINIT; --targets selects it by its row name.
litargets=$(sed -n 's/^SMOKE_LIBINIT=//p' "$tree/share/fpc-toolchain/toolchain.conf" 2>/dev/null)
for li in riscv64:riscv64 loongarch64:loong64; do
  pkg=libc6-dev-${li#*:}-cross; cpu=${li%:*}; li=$cpu-linux:libinit
  [ $emu = 1 ] && [ "$hostos" = linux ] && [ -d "$units/$cpu-linux" ] || continue
  case ",$litargets," in *",$cpu-linux,"*) ;; *) continue ;; esac
  [ -z "$only" ] || case ",$only," in *",$li,"*) ;; *) continue ;; esac
  d=$out/libinit-$cpu; rm -rf "$d"; mkdir -p "$d"; cp "$here"/smoke-libinit/* "$d/"
  c=ok; l=ok; r=ok; detail='libinit ok'; sys=/usr/$cpu-linux-gnu
  q=$(command -v "qemu-$cpu-static" || command -v "qemu-$cpu" || true)
  if [ -z "$q" ] || [ ! -e "$sys/lib/crt1.o" ]; then
    c=-; l=-; r=FAIL; detail="needs qemu-$cpu and $sys/lib ($pkg)"
  else
    for w in "-O2" "-O2 -CX -XX"; do
      for s in initlib inithost; do
        # shellcheck disable=SC2086
        (cd "$d" && limit 300 $fpc "-P$cpu" -Tlinux $w -Cg "-XR$sys" "-Fl$sys/lib" $s.pas > $s.log 2>&1) ||
          { c=FAIL; l=-; r=-; detail="$w: $(grep -m1 -iE 'error|fatal' "$d/$s.log" | cut -c1-120)"; break 2; }
      done
      # a C library other than glibc calls DT_INIT and DT_FINI too
      if ! LC_ALL=C readelf -dW "$d/libinitlib.so" > "$d/dynamic" 2>&1; then
        r=FAIL; detail="$w: readelf: $(head -n 1 "$d/dynamic" | cut -c1-100)"; break
      fi
      if grep -qE '\((INIT|FINI)\)' "$d/dynamic"; then
        r=FAIL; detail="$w: the library has DT_INIT or DT_FINI next to its arrays"; break
      fi
      for a in '' close; do
        txt=$(limit 120 "$q" -L "$sys" "$d/inithost" "$d/libinitlib.so" $a 2>&1); x=$?
        want=$(printf 'start\nstarts: 1\nend'); [ -z "$a" ] || want=$(printf '%s\nclosed' "$want")
        if [ $x != 0 ] || [ "$txt" != "$want" ]; then
          r=FAIL; detail="$w $a: exit $x, output: $(printf '%s' "$txt" | tr '\n' ',' | cut -c1-90)"; break 2
        fi
      done
    done
  fi
  printf '%s\t%s\t%s\t%s\t%s\n' "$li" "$c" "$l" "$r" "$detail" >> "$out/smoke.tsv"
  printf '%-24s compile=%-4s link=%-9s run=%-11s %s\n' "$li" "$c" "$l" "$r" "$detail" >&2
done

# Thumb code for 32-bit ARM processors before Thumb-2 (issue #259): the programs of smoke-thumb1/ check its faults, and
# four of the programs next to this script found some of them. They are built for ARMv4T, ARMv5TE, ARMv6Z and ARMv6-M,
# with -O-, -O2 and -O3, and QEMU runs them as such a processor (as its newest one for ARMv6-M, whose code the units'
# ARM code can call only there). They also run as ARM code for ARMv4T, whose calls and returns changed with them, and
# as Thumb-2 code for ARMv7-A and ARMv7-R. The frame pointer of that code is not the one of Thumb code for the
# processor that the units are built for (issue #263; thumbgenericunit.pas is built for ARMv4T once for that check, and
# its source is then removed, or the compiler would build the unit again for the program's processor),
# and only ARMv7-R has a divide instruction in Thumb code there (issue #262). For the first three processors,
# thumbhost.pas then loads the library thumblib.pas, whose code must not have absolute addresses when it is built with
# -Cg; ARMv6-M has no systems that load libraries. That needs the C library, as the row above does. Runs with
# --emulators on Linux hosts that have the target's units when the build lists it in SMOKE_THUMB1; --targets selects
# it by its row name, arm-linux:thumb1.
th=arm-linux:thumb1
thtargets=$(sed -n 's/^SMOKE_THUMB1=//p' "$tree/share/fpc-toolchain/toolchain.conf" 2>/dev/null)
if [ $emu = 1 ] && [ "$hostos" = linux ] && [ -d "$units/arm-linux" ] &&
   case ",$thtargets," in *,arm-linux,*) true ;; *) false ;; esac &&
   { [ -z "$only" ] || case ",$only," in *",$th,"*) true ;; *) false ;; esac; }; then
  d=$out/thumb1; rm -rf "$d"; mkdir -p "$d"
  cp "$here"/smoke-thumb1/* "$here"/smoke-{a64calls,notsmall,optvalue,strength}.pas "$d/"
  c=ok; l=ok; r=ok; detail=; sys=/usr/arm-linux-gnueabi
  q=$(command -v qemu-arm-static || command -v qemu-arm || true)
  if [ -z "$q" ] || [ ! -e "$sys/lib/crt1.o" ]; then
    c=-; l=-; r=FAIL; detail="needs qemu-arm and $sys/lib (libc6-dev-armel-cross)"
  else
    # shellcheck disable=SC2086
    if ! (cd "$d" && mkdir -p generic && limit 300 $fpc -Parm -Tlinux -CpARMV4T -CIthumb -O2 -FUgeneric \
          thumbgenericunit.pas > generic.log 2>&1 && rm thumbgenericunit.pas); then
      c=FAIL; l=-; r=-; detail="thumbgenericunit: $(grep -m1 -iE 'error|fatal' "$d/generic.log" | cut -c1-120)"
    fi
    for w in ARMV4T:ti925t ARMV5TE:arm926 ARMV6Z:arm1176 ARMV6M:max ARMV4T:ti925t:arm ARMV7A:max:thumb2 \
             ARMV7R:max:thumb2; do
      [ $c = ok ] || break
      p=${w%%:*}; k=${w#*:}; k=${k%%:*}; i=thumb; [ "${w##*:}" != arm ] || i=arm
      for o in O- O2 O3; do
        for s in thumb{ref,not,rol,mul,div,call,byte,word,int64,frame,signal,generic} \
                 smoke-{a64calls,notsmall,optvalue,strength}; do
          v=$p-$i-$o; mkdir -p "$d/$v"
          # $fpc is a command and its options: split it on purpose
          # shellcheck disable=SC2086
          if ! (cd "$d" && limit 300 $fpc -Parm -Tlinux "-Cp$p" "-CI$i" "-$o" "-Fu$d/generic" -FU"$d/$v" \
                -FE"$d/$v" $s.pas \
                > "$v-$s.log" 2>&1); then
            c=FAIL; l=-; r=-; detail="$v $s: $(grep -m1 -iE 'error|fatal' "$d/$v-$s.log" | cut -c1-120)"; break 3
          fi
          if ! { txt=$(limit 60 "$q" -cpu "$k" "$d/$v/$s" 2>&1) && grep -q "${s#smoke-} ok" <<< "$txt"; }; then
            r=FAIL; detail="$v $s: $(head -n 1 <<< "$txt" | cut -c1-120)"; break 3
          fi
        done
      done
      detail="thumb1 ok (ARMV4T ARMV5TE ARMV6Z ARMV6M; ARMV4T as ARM code; ARMV7A ARMV7R)"
      case $w in ARMV6M:* | *:arm | *:thumb2) continue ;; esac
      # shellcheck disable=SC2086
      if ! (cd "$d" && for s in thumblib thumbhost; do
              limit 300 $fpc -Parm -Tlinux "-Cp$p" -CIthumb -Cg -O2 "-XR$sys" "-Fl$sys/lib" -FU"$d/$v" \
                -FE"$d/$v" $s.pas || exit; done) > "$d/$v-library.log" 2>&1; then
        c=FAIL; l=-; r=-; detail="$v library: $(grep -m1 -iE 'error|fatal' "$d/$v-library.log" | cut -c1-120)"; break
      fi
      if ! { txt=$(limit 60 "$q" -L "$sys" "$d/$v/thumbhost" "$d/$v/libthumblib.so" 2>&1) &&
             grep -q "thumbhost ok" <<< "$txt"; }; then
        r=FAIL; detail="$v library: $(head -n 1 <<< "$txt" | cut -c1-120)"; break
      fi
      if ! LC_ALL=C readelf -rW "$d/$v/thumblib.o" > "$d/$v.relocs" 2>&1; then
        r=FAIL; detail="$v library: readelf: $(head -n 1 "$d/$v.relocs" | cut -c1-100)"; break
      fi
      txt=$(awk '/^Relocation section/ { s = $3 } s ~ /rel\.text/ && $3 == "R_ARM_ABS32" { print $5; exit }' \
        "$d/$v.relocs")
      if [ -n "$txt" ]; then r=FAIL; detail="$v library: the code has the absolute address of $txt" ; break; fi
    done
  fi
  printf '%s\t%s\t%s\t%s\t%s\n' "$th" "$c" "$l" "$r" "$detail" >> "$out/smoke.tsv"
  printf '%-24s compile=%-4s link=%-9s run=%-11s %s\n' "$th" "$c" "$l" "$r" "$detail" >&2
fi

# records by value between C and Pascal (issue #197): smoke-crecord/crecord.c, built with the host's C compiler, and
# smoke-crecord/crecord.pas call each other with 25 types of records, in registers and on the stack. Runs with -O1 and
# -O2 on the hosts listed in SMOKE_CRECORD, and fails where there is no C compiler; --targets selects it by its row
# name, <host>:crecord.
cr="$hostcpu-$hostos:crecord"
crhosts=$(sed -n 's/^SMOKE_CRECORD=//p' "$tree/share/fpc-toolchain/toolchain.conf" 2>/dev/null)
if case ",$crhosts," in *",$hostcpu-$hostos,"*) true ;; *) false ;; esac &&
   { [ -z "$only" ] || case ",$only," in *",$cr,"*) true ;; *) false ;; esac; }; then
  d=$out/crecord; rm -rf "$d"; mkdir -p "$d"
  cp "$here"/smoke-crecord/* "$d/"
  t=$cr; c=ok; l=ok; r=ok; detail=
  cc=$(command -v cc || command -v clang || command -v gcc || true)
  if [ -z "$cc" ]; then
    c=FAIL; l=-; r=-; detail='no C compiler for crecord.c'
  elif ! (cd "$d" && "$cc" -O1 -c -o crecordc.o crecord.c > cc.log 2>&1); then
    c=FAIL; l=-; r=-; detail="crecord.c: $(grep -m1 error "$d/cc.log" | cut -c1-120)"
  else
    for w in O1 O2; do
      mkdir -p "$d/$w"
      # $fpc is a command and its options: split it on purpose
      # shellcheck disable=SC2086
      if ! (cd "$d" && limit 300 $fpc "-$w" -Fo"$d" -FU"$d/$w" -FE"$d/$w" crecord.pas > "$w.log" 2>&1); then
        c=FAIL; l=-; r=-; detail="$w: $(grep -m1 -iE 'error|fatal' "$d/$w.log" | cut -c1-120)"; break
      fi
      if ! { txt=$(limit 60 "$d/$w/crecord" 2>&1) && grep -q "crecord ok" <<< "$txt"; }; then
        r=FAIL; detail="$w: $(echo "$txt" | tail -n 1 | cut -c1-120)"; break
      fi
      detail="crecord ok (O1 O2)"
    done
  fi
  printf '%s\t%s\t%s\t%s\t%s\n' "$t" "$c" "$l" "$r" "$detail" >> "$out/smoke.tsv"
  printf '%-24s compile=%-4s link=%-9s run=%-11s %s\n' "$t" "$c" "$l" "$r" "$detail" >&2
fi

# the frame information of x86 Linux programs (.debug_frame, issues #194 and #200): smoke-frameinfo/frameinfo.pas is
# built with -g, and check.awk follows the stack pointer through its routines, for x86_64 also through those of the
# RTL, and compares the places of the caller's frame and registers with the frame information. The i386 program covers
# the registers that such code saves with a mov; the i386 RTL has assembler routines without frame information. It is
# left out when the i386 units are not installed, unless with --emulators. Runs with -O1, -O2 and -O4 on the hosts
# listed in SMOKE_FRAMEINFO, and needs objdump and readelf, which come with the linker (binutils); --targets selects
# it by its row name, <host>:frameinfo.
fi="$hostcpu-$hostos:frameinfo"
fihosts=$(sed -n 's/^SMOKE_FRAMEINFO=//p' "$tree/share/fpc-toolchain/toolchain.conf" 2>/dev/null)
if case ",$fihosts," in *",$hostcpu-$hostos,"*) true ;; *) false ;; esac &&
   { [ -z "$only" ] || case ",$only," in *",$fi,"*) true ;; *) false ;; esac; }; then
  d=$out/frameinfo; rm -rf "$d"; mkdir -p "$d"
  cp "$here"/smoke-frameinfo/* "$d/"
  t=$fi; c=ok; l=ok; r=ok; detail=
  # the archive of a host has only its own units; a run with --emulators is one with all targets, and needs i386
  ways=(O1 O2 O4)
  if [ -d "$units/i386-linux/rtl" ] || [ $emu = 1 ]; then ways+=(i386-O1 i386-O2 i386-O4); fi
  for w in "${ways[@]}"; do
    mkdir -p "$d/$w"
    case $w in
      i386-*) opts=(-Pi386 -Tlinux "-${w#i386-}")
        check=(-v word=4 -v 'only=P$FRAMEINFO' -v routines=12 -v moves=10) ;;
      *) opts=("-$w"); check=() ;;
    esac
    # $fpc is a command and its options: split it on purpose
    # shellcheck disable=SC2086
    if ! (cd "$d" && limit 300 $fpc -g "${opts[@]}" -FU"$d/$w" -FE"$d/$w" frameinfo.pas > "$w.log" 2>&1); then
      c=FAIL; l=-; r=-; detail="$w: $(grep -m1 -iE 'error|fatal' "$d/$w.log" | cut -c1-120)"; break
    fi
    if ! { txt=$(limit 60 "$d/$w/frameinfo" 2>&1) && grep -q "frameinfo ok" <<< "$txt"; }; then
      r=FAIL; detail="$w: $(echo "$txt" | tail -n 1 | cut -c1-120)"; break
    fi
    LC_ALL=C objdump -d --no-show-raw-insn "$d/$w/frameinfo" > "$d/$w.code" 2> "$d/$w.log"
    LC_ALL=C readelf -W --debug-dump=frames-interp "$d/$w/frameinfo" > "$d/$w.frames" 2>> "$d/$w.log"
    if ! awk "${check[@]}" -f "$d/check.awk" "$d/$w.code" "$d/$w.frames" > "$d/$w.check" 2>&1; then
      r=FAIL; detail="$w: $(tail -n 1 "$d/$w.check" | cut -c1-120)"; break
    fi
    # the check must refuse frame information without its first rules, with an unknown CFA and with wrong places
    for bad in 'first { first = 0; next } $1 == "LOC" { first = 1 } 1' '{ sub(/ [re]sp[+]/, " rax+") } 1' \
      '/^0/ { sub(/ c-[0-9]+ /, " c-1 ") } 1'; do
      LC_ALL=C awk "$bad" "$d/$w.frames" > "$d/$w.bad"
      if awk "${check[@]}" -f "$d/check.awk" "$d/$w.code" "$d/$w.bad" > /dev/null 2>&1; then
        r=FAIL; detail="$w: the check accepts wrong frame information"; break 2
      fi
    done
    detail="$detail${detail:+, }$w: $(tail -n 1 "$d/$w.check" | cut -d ' ' -f 1-4)"
  done
  if [ "$r" = ok ]; then detail="frameinfo ok ($detail wrong)"; fi
  printf '%s\t%s\t%s\t%s\t%s\n' "$t" "$c" "$l" "$r" "$detail" >> "$out/smoke.tsv"
  printf '%-24s compile=%-4s link=%-9s run=%-11s %s\n' "$t" "$c" "$l" "$r" "$detail" >&2
fi

# a unit with a generic function that has a generic function reference in its header, compiled in the same run as a
# program that uses it (smoke-genheader/, patch 0344, issue #231). The compiler read a type that it had freed, and only
# what the memory held by then decided whether that showed. The length of the output directory's name moves that memory,
# so the row compiles the program into directories with names of 1 to 60 characters. Without the patch, some of them
# fail. Runs on the hosts listed in SMOKE_GENHEADER; --targets selects it by its row name, <host>:genheader
gh="$hostcpu-$hostos:genheader"
ghhosts=$(sed -n 's/^SMOKE_GENHEADER=//p' "$tree/share/fpc-toolchain/toolchain.conf" 2>/dev/null)
if case ",$ghhosts," in *",$hostcpu-$hostos,"*) true ;; *) false ;; esac &&
   { [ -z "$only" ] || case ",$only," in *",$gh,"*) true ;; *) false ;; esac; }; then
  d=$out/genheader; rm -rf "$d"; mkdir -p "$d"
  t=$gh; c=ok; l=ok; r=ok; detail=; failed=0; first=
  for n in {1..60}; do
    # no unit of an earlier compile may be found, so each directory goes once the compiler is done with it
    o=$d/$(printf "%0${n}d" 0); mkdir "$o"
    # $fpc is a command and its options: split it on purpose
    # shellcheck disable=SC2086
    if ! (cd "$here/smoke-genheader" &&
          limit 300 $fpc -FE"$o" -FU"$o" -o"$o/genheader" genheader.pas > "$d/$n.log" 2>&1); then
      failed=$((failed + 1)); first=${first:-$n}
    elif [ "$n" = 60 ]; then
      # the program must also end without an error (pipefail)
      detail=$(limit 120 "$o/genheader" 2>&1 | tail -n 1) && [ "$detail" = 'genheader ok' ] || r=FAIL
    fi
    rm -rf "$o"
  done
  if [ "$failed" != 0 ]; then
    c=FAIL; l=-; r=-
    detail="$failed of 60 compiles failed: $(grep -m1 -iE 'error|fatal|exception' "$d/$first.log" | cut -c1-120)"
  fi
  printf '%s\t%s\t%s\t%s\t%s\n' "$t" "$c" "$l" "$r" "$detail" >> "$out/smoke.tsv"
  printf '%-24s compile=%-4s link=%-9s run=%-11s %s\n' "$t" "$c" "$l" "$r" "$detail" >&2
fi

# the soname of a library whose file name is longer than 72 characters (3.3.1's patch 0227, 3.2.4's patch 0008, issue
# #130). The linker takes such a name, so only the recorded one shows whether the compiler passed all of it. Runs on
# the hosts listed in SMOKE_SONAME, and needs readelf, which comes with the linker (binutils); --targets selects it by
# its row name, <host>:soname
sn="$hostcpu-$hostos:soname"
snhosts=$(sed -n 's/^SMOKE_SONAME=//p' "$tree/share/fpc-toolchain/toolchain.conf" 2>/dev/null)
if case ",$snhosts," in *",$hostcpu-$hostos,"*) true ;; *) false ;; esac &&
   { [ -z "$only" ] || case ",$only," in *",$sn,"*) true ;; *) false ;; esac; }; then
  d=$out/soname; rm -rf "$d"; mkdir -p "$d"
  cat > "$d/snlib.pas" <<'PAS'
library snlib;
function Answer: LongInt; cdecl;
begin
  Answer := 42;
end;
exports
  Answer;
end.
PAS
  t=$sn; c=ok; l=ok; r=ok; detail=
  name=lib$(printf 'a%.0s' {1..75}).so.1
  # $fpc is a command and its options: split it on purpose
  # shellcheck disable=SC2086
  if ! (cd "$d" && limit 300 $fpc -FU"$d" -o"$d/$name" snlib.pas > snlib.log 2>&1); then
    c=FAIL; l=-; r=-; detail="$(grep -m1 -iE 'error|fatal' "$d/snlib.log" | cut -c1-120)"
  else
    dyn=$(LC_ALL=C readelf -d "$d/$name" 2>&1)
    got=$(sed -n 's/.*(SONAME).*\[\(.*\)\]$/\1/p' <<< "$dyn")
    if [ -z "$got" ]; then
      r=FAIL; detail="no soname read: $(tail -n 1 <<< "$dyn" | cut -c1-120)"
    elif [ "$got" = "$name" ]; then
      detail="soname ok (${#got} characters)"
    else
      r=FAIL; detail="soname has ${#got} of ${#name} characters: $got"
    fi
  fi
  printf '%s\t%s\t%s\t%s\t%s\n' "$t" "$c" "$l" "$r" "$detail" >> "$out/smoke.tsv"
  printf '%-24s compile=%-4s link=%-9s run=%-11s %s\n' "$t" "$c" "$l" "$r" "$detail" >&2
fi
