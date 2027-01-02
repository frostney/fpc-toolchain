# Design

How this repository builds, packages and installs Free Pascal. Each version has a directory,
`versions/<version>/`, with `toolchain.conf`, `patches/`, `targets.tsv` and `MATRIX.md`. Scripts, workflows and
the action are shared; every script takes the version (`fetch-source.sh 3.3.1 DIR`,
`build-toolchain.sh --version 3.3.1 ...`).

## Source

`scripts/fetch-source.sh` builds the exact source tree:

1. Shallow-fetch `FPC_SOURCE_COMMIT` from GitLab.
2. Apply `versions/<version>/patches/` with `git am`, in name order.
3. Check the result against `FPC_EXPECT_TREE` (a git tree hash), if set.

| | 3.2.4 | 3.3.1 |
|---|---|---|
| base | `release_3_2_4-branch` at `82947b0d`: tag `release_3_2_4_rc2` plus 8 commits, the commit the final will be cut from | `main` at `fa51767875` |
| patches | 2 fcl-process fixes from `fixes_3_2`, and our fixes of a function result (3.3.1's 0146), of an inlined nested routine (3.3.1's 0144), of paths quoted for a POSIX shell (3.3.1's 0165), of an x86_64 peephole rule that read a memory operand as a register (from 3.3.1's 0201), of the atomic functions' memory order (3.3.1's 0223), of a macOS program's stack size (from 3.3.1's 0222), of long library names cut on Linux and BSD (3.3.1's 0227), of stack overflows that ended a Windows program without a message (3.3.1's 0228 and 0229), of a caller's registers on 64-bit Windows (3.3.1's 0296), of the address that a C function returns (3.3.1's 0297 and 0299), of records of one `Single` or `Double` on 64-bit Windows (from `main`), of the values that the `Rtti` unit passes (3.3.1's 0298 and 0302), of specialized routines in except blocks (3.3.1's 0303), of `Extended` arguments on the stack on x86_64 Linux and macOS (3.3.1's base has it), of records of a one-element array of floats on AArch64 (3.3.1's 0305), of the calls that `ffi.manager` makes (3.3.1's 0307), of records with variants from another unit (3.3.1's 0310), of values that C functions take on the stack on other processors (3.3.1's 0311), of the type information on 32-bit ARM and MIPS (3.3.1's 0312), of the start of a SPARC64 program that uses a shared library (3.3.1's 0313), of the C ABI of SPARC64 (3.3.1's 0315), of floating-point fields of packed records on SPARC64 and MIPS (3.3.1's 0316), of byte stores on MIPS (3.3.1's 0317), of packed and nested records in C functions (3.3.1's 0318), of the rest of the type information (3.3.1's 0319), of records with a class variable (3.3.1's base has it), of parts of fields in small records on PowerPC (from 3.3.1's 0314), of the management operators of class variables (3.3.1's base has it), of two kinds of parameters on AArch64 (3.3.1's base has it), of records on the stack of AArch64 macOS (3.3.1's 0321), of copies with `-Os` on AArch64 (3.3.1's base has it), of packed records at odd addresses on MIPS and SPARC (3.3.1's base has it), of numbers at odd addresses there (3.3.1's 0329), of generics in expressions (3.3.1's 0336), of the start files of a library on Linux (3.3.1's 0338), of an `Int64` beside a 32 KB boundary on MIPS (3.3.1's 0340), of records of floating-point numbers on AArch64 and of small aligned ones on x86_64 (3.3.1's 0341 and 0343), of arguments on the stack with ARM's hard float (from 3.3.1's 0342), of the frame information on x86 (3.3.1's 0325), of the stack after a call on m68k (3.3.1's 0327), of the calls that `ffi.manager` makes on SPARC64 and MIPS (from 3.3.1's 0328), of the SSE registers on i386 (3.3.1's 0348), of numbers with optimization on MIPS, PowerPC64 and SPARC (3.3.1's 0358, 0360 and 0362), of divisions that need 64 bits (3.3.1's 0395), of shifts of an `Int64` on SPARC and m68k (3.3.1's 0396 and 0397), of the end of a program with the C library on ARM Linux (3.3.1's 0409), of backtraces on a coroutine's stack (from 3.3.1's 0410), of exceptions without memory (3.3.1's 0435), of overflow checks after an addition of 0 (3.3.1's 0436), of a second free that `heaptrc` reported for the first one (3.2.4 only) and, from upstream, of `ToArray` of a collection without an enumerator (3.3.1's 0408) | the bug-hunt series, the wasm32 work, the TLS model of libraries, x86_64 code generation work and anonymous function fixes |
| compiler defines | none | `tls_threadvars` |

`scripts/update-series.sh <version> <url>#<ref>` replaces `patches/` with the commits of a branch on top of the base and
updates `FPC_EXPECT_TREE`. Patches by `SERIES_AUTHOR` (in `toolchain.conf`) get that author's address.

We carry our patches here only and keep them out of upstream submissions. A fix stays in
`versions/<version>/patches/` until the pinned base includes it. We also backport fixes that are already merged
upstream.

The PPU format changed in 3.3.1+18 ([custom attributes](versions/3.3.1/patches/README.md#custom-attributes)) and in
3.3.1+21 ([calls on AArch64](versions/3.3.1/patches/README.md#calls-on-aarch64-and-processor-names)). It changes again
in 3.3.1+23, and in 3.2.4 after 3.2.4-rc2+4, with the patches 0310 and 0022
([records with variants](versions/3.3.1/patches/README.md#records-with-variants-from-another-unit)),
and in 3.3.1+28 with the patch 0450 ([named `Currency` constants](versions/3.3.1/patches/README.md#named-currency-constants)).
For a release with upgrade instructions, add `versions/<version>/releases/<tag>.md`.
`scripts/release-notes.sh` includes that text only for the matching tag. Before tagging, check the rendered
notes. If the tag changes, rename the note and update its links to point to the new tag.

For 3.2.4 final: point `FPC_SOURCE_COMMIT` at the `release_3_2_4` tag, drop the patches the final contains, set
`FPC_UPSTREAM_MINORPATCH=` and tag `3.2.4-b1`.

## Builds and tags

The build writes `<upstream minorpatch>+<N>` into `version.pas`. `fpc -iW` then prints the build
(`3.2.4-rc2+1`, `3.3.1+1`). `fpc -iV`, the unit directory, `$fpcversion` and `FPC_FULLVERSION` stay upstream's.

The release tag is the build with `-b` instead of `+` (`3.2.4-rc2-b1`), so URLs need no escaping. `N` goes up
for any change that can change the output and restarts at 1 when the upstream version changes. The installers
and the action accept either form.

A tag builds only its version (`3.2.4-rc2-b1` builds 3.2.4), and each version has its own releases and
`SHA256SUMS`.

`FPC_COMPILER_DEFINES` in `toolchain.conf` names the defines every compiler is built with, native, cross and
canadian alike (make `OPT=-d<name>`, added to `LOCALOPT` where that is given, since `compiler/Makefile` then ignores
`OPT`; the RTL and packages builds see them too and ignore them). With
`tls_threadvars`, the compilers for Linux x86_64, i386 and arm and for FreeBSD i386 put threadvars in ELF TLS
sections (`%fs`/`%gs` on x86) instead of finding each one through `pthread_getspecific`
(`compiler/systems/i_linux.pas`, `i_bsd.pas`). Programs use the local-exec model and libraries global-dynamic:
patch 0079 switches a library or package to it, which the compiler otherwise did only with `-Cg`. The smoke row
`<host>:threads` (Linux hosts) runs a program and a library with threadvars across threads.

Each archive carries `share/fpc-toolchain/BUILDINFO` (build, source commit, patch series hash, tree, bootstrap
compiler, build run), `targets.tsv`, `cross-status.tsv` and the installer scripts.

### Calculations to check before a tag

A wrong type or scale of a quotient often shows only in what comes after the division. `scripts/quotient-uses.py`
writes programs for `Currency`, `Int64`, `LongInt` and types with a small range. They pass each quotient and remainder
through conversions to all integer types, `+`, `-`, `*`, comparisons and a second division. Each result is calculated
with constants, with numbers that an `inline` function knows and with numbers the compiler cannot know, and compared
with the script's own. Before each tag, run the full set for every processor whose code generator or the shared part
of the compiler changed, on Linux with QEMU, WebAssembly with Wasmtime and Windows with Wine:

    scripts/quotient-uses.py run --runner qemu-aarch64-static -- <root>/bin/fpc-3.3.1 -Paarch64 -Tlinux

Without `--runner`, the programs run on the machine itself. It exits with 1 if a program does not compile or a number is
wrong. The small part, `scripts/smoke-quotuse.pas`, is the smoke row `<target>:quotuse`. After a change of the script,
write it again with `scripts/quotient-uses.py smoke`. CI compares the two.

The programs of the type `amounts` add, subtract, multiply and divide (`/`) `Currency` numbers and whole numbers.

The compiler also calculates constants itself and replaces many operators that have one. `scripts/constant-forms.py`
writes expressions with one or two operators whose operands are `Currency`, `Int64` or `LongInt` numbers near 0 and at
the ends of their types: as variables, typed and untyped constants and results of `inline` functions. Each has to give
the number or the exception that the same expression gives with variables only. Where constants alone pass the `Int64`
numbers, the compiler may refuse the expression, or give the exact result if it fits again. Without checks, it may only
refuse one below `Low(Int64)` or above `High(QWord)`. It may also refuse constants that pass the `Currency` numbers:
any step where a `Currency` is an `Int64`, and elsewhere a product of two amounts, the result, or a whole number
beside an amount. Any other refusal is wrong, also of an expression that raises an exception with variables. Run it
before each tag too, and give it the last release with `--old`:

    scripts/constant-forms.py --runner qemu-aarch64-static --old "last=<old root>/bin/fpc-3.3.1 -Paarch64 -Tlinux" \
      -- <root>/bin/fpc-3.3.1 -Paarch64 -Tlinux

It exits with 1 if an expression is wrong that the older compiler has right.

Variables cannot show whether a constant that does not fit is refused, since a calculation with them wraps.
`scripts/currency-constants.py` compares calculations with `Currency` constants to exact arithmetic, each of them in
place, as a named constant and as a default parameter. They have numbers with up to eight decimals and `Double`
variables too. Only the nearest amount is right. It checks that the compiler refuses those that do not fit, and no
other. Run it before each tag too. It takes a few seconds:

    scripts/currency-constants.py --runner qemu-aarch64-static -- <root>/bin/fpc-3.3.1 -Paarch64 -Tlinux

It exits with 1 if a calculation is wrong. Run it once with a compiler that itself runs on ARM64 too, such as on a Mac
with Apple silicon, and without `--runner`. What a `Double` that is too large becomes as an integer depends on the
processor of the compiler, so a cross compiler cannot show such a fault. And for i386 and x86_64 Linux, a compiler that
runs on ARM64 calculates in software, and one that runs on x86_64 with the processor: run it with both.

`scripts/currency-rates.py` calculates with random `Currency` amounts and ten rates such as 1.19: products, sums,
quotients and several steps, each rate as a number, a named constant and a `Double` variable. It compares the stored
amounts and all six comparisons with whole-number arithmetic. Where `Currency` is an integer, it exits with 1 if a
result below 100 billion is wrong, or a larger one of a single product or sum with a number in the source. In the other
calculations, a `Double` loses digits above that, so compare the result with the last release:

    scripts/currency-rates.py --runner qemu-aarch64-static --save last -- <old root>/bin/fpc-3.3.1 -Paarch64 -Tlinux
    scripts/currency-rates.py --runner qemu-aarch64-static --compare last -- <root>/bin/fpc-3.3.1 -Paarch64 -Tlinux

These scripts try lists of forms. `scripts/currency-expressions.py` puts calculations and comparisons with `Currency`
together at random, and compares them with exact arithmetic. It is for targets where `Currency` is an integer, and exits
with 1 if one is wrong. Run it with a few seeds before each tag, and after each change to these calculations:

    scripts/currency-expressions.py --seed 7 --runner qemu-aarch64-static -- <root>/bin/fpc-3.3.1 -Paarch64 -Tlinux

`scripts/constant-types.py` compares the types of about two thousand calculations with constants, one of them an `Int64`,
a `QWord` or a range of `Int64` numbers, with those of the same calculations with variables. It takes a few seconds and
the same options. It exits with 1 if a type differs. Run it before each tag too.

`scripts/number-literals.py` compares numbers in the source, and the same numbers read by `Val` and `ReadStr`, with the
nearest `Single`, `Double` and `Extended`. Many lie close to the middle between two of these, where a small error gives
the wrong one. It also takes every power of ten from 1E-5000 to 1E5000. It takes the same options, and about a minute
for 400 numbers of each of its other twelve kinds. It exits with 1 if a number is wrong. Run it before each tag too, and
once for x86_64 Linux, whose largest type is an `Extended`:

    scripts/number-literals.py --runner qemu-aarch64-static -- <root>/bin/fpc-3.3.1 -Paarch64 -Tlinux

The result of an operator can lie outside the range of its operands. `scripts/range-operators.py` uses 26 operators and
formulas on numbers of ten ranges, such as `-3000000000..100`, and compares the results with the ends of the range. Each
has to be right with numbers that an `inline` function knows and with numbers the compiler cannot know. Run it before
each tag too:

    scripts/range-operators.py run --runner qemu-aarch64-static -- <root>/bin/fpc-3.3.1 -Paarch64 -Tlinux

## Release assets

| asset | contents |
|---|---|
| `fpc-<tag>-<host>.tar.xz` (`.zip` on Windows) | compiler, tools, every cross compiler that host ships, its GNU binutils and wasm-ld (`cross/bin`, wasm-ld's libraries in `cross/lib`), the host's own units |
| `fpc-<tag>-units-<target>.tar.xz` (and `.zip` when a Windows host ships it) | RTL and packages for one target, for every host; for a target in `WASI_SDK_TARGETS`, also the wasi-sdk sysroot (`wasi-sysroot/`); for a target in `WASM_EXNREF_TARGETS`, also native `exnref` exception units (`exnref/`) |
| `fpc-<tag>-source.tar.xz`, `fpc-<tag>-source-patches.tar.xz` | the complete source as built, and the patches |
| `binutils-2.42.tar.xz` | the source of the GNU binutils that `cross/bin` ships |
| `SHA256SUMS` | every file above |

Units don't depend on the host, so one units archive serves all hosts. A host archive with every target's units
would be 1-3 GB.

## Targets per host

`versions/<version>/targets.tsv` has one row per target the compiler knows: class, the hosts that ship it, the
binutils prefix, build options and notes. Classes:

- **internal**: FPC's own assembler and linker.
- **clang**: clang assembles (aarch64-win64, Darwin, iOS).
- **binutils**: needs GNU `as` and `ld`.
- **sdk**: units build; linking needs a vendor SDK or sysroot we don't ship.
- **excluded**: not shipped. The notes say why: no free assembler or linker, a dead platform, or a compiler bug.

Every host ships every class but `excluded`. `scripts/build-binutils.sh` builds GNU binutils 2.42 (sha256-pinned)
for each prefix a host needs (`binutils-triples.sh`): natively on Linux and macOS, and for Windows on Linux with
llvm-mingw (`--host x86_64-w64-mingw32`, static). CI caches them per host and target list. They go into the
build's `cross/bin`, and its `fpc.cfg` finds them with `-FD` and maps each target to its prefix
(`-XPaarch64-linux-gnu-`; FPC's default `aarch64-linux-` matches no distribution).

wasm32-wasip1 programs link C libraries (ICU4C, for example) only through wasm-ld, with FPC's external linker
(`-Xe`): FPC's internal wasm linker reads no COMDAT groups or init functions (constructors), nor some of the
relocations that clang emits. For a version whose `toolchain.conf` sets `WASI_SDK_TARGETS` (3.3.1: `wasm32-wasip1`),
`scripts/wasi-sdk.sh` takes wasm-ld and a sysroot from wasi-sdk 34's prebuilt release, sha256-pinned, which has a
build for each of the six hosts. wasm-ld goes into `cross/bin`, with the LLVM libraries it loads in `cross/lib`
(Linux, macOS; on Windows it needs the Microsoft Visual C++ runtime, as wasi-sdk's own tools do, and wasi-sdk's
arm64-windows build is x64, which Windows 11 on Arm runs under emulation). The sysroot, the same for every host, goes
into the target's units archive as `units/wasm32-wasip1/wasi-sysroot`: wasi-libc and its emulation libraries and
compiler-rt's builtins in `lib/wasm32-wasip1`, libc++ and libc++abi in its `noeh/` and `eh/` (built without and with
wasm exceptions) and libunwind in `eh/`, without headers, LTO bitcode or shared libraries, since FPC links these
archives and compiles no C. The installers add `lib/wasm32-wasip1` and its `noeh/`, wasi-sdk's default, to `fpc.cfg`
(`-Fl`), for wasip1 but not wasip1threads, which defines `WASIP1` too. Patches 0148-0151 make the rest work: the RTL
starts the heap at `__heap_base` (the internal linker now defines it too), the external linker passes `$linklib` and
`-Fl` to wasm-ld, and the RTL unit `wasilibc`, used first, links libc and the builtins, puts the malloc family on the
FPC heap (wasi-libc's dlmalloc would take the same memory) and runs the C constructors and exit handlers.

For a target in `WASM_EXNREF_TARGETS` (3.3.1: `wasm32-wasip1`), `build-toolchain.sh` builds a second set of RTL
(including `wasilibc`) and packages in a clean source copy with `CROSSOPT=-CTwasmexceptions` and ships them inside
the target's units archive as `units/<target>/exnref/`. The installers add `-Fu` entries for `exnref/*` and
`exnref/rtl` to `fpc.cfg` under `#IFDEF FPC_WASM_EXNREF_EXCEPTIONS` (for `wasip1`, not `wasip1threads`), after the
default `-Fu` lines so FPC's `AddPath(..., true)` prepends them ahead of the branchful units. Because they live one
level deeper than `units/wasm32-wasip1/*`, branchful compilations never see them. Patches 0152-0154 complete the
support: `-CT` is parsed in the first option pass so `fpc.cfg` sees `FPC_WASM_EXNREF_EXCEPTIONS` when a program passes
`-CTwasmexceptions` (both via plain `fpc` and via `fpc-3.3.1`'s `-n @etc/fpc.cfg`), every native WebAssembly catch
landing pad restores `__stack_pointer` from the procedure's frame pointer (preventing linear-stack leaks across caught
exceptions in a loop or across C callbacks), and `TWasmObjOutput` records `+exception-handling` and `+reference-types`
in `target_features`. `fpc.cfg` keeps `wasi-sysroot/lib/wasm32-wasip1/noeh` as the default C++ library path even under
`-CTwasmexceptions` because `-fno-exceptions` C++ libraries (such as ICU4C) link against `noeh/libc++.a` and
`noeh/libc++abi.a` without `libunwind`; `-fwasm-exceptions` C++ code overrides it with `-Fl.../eh` on the command line.

Limits:

- Hosts without an 80-bit `Extended` build x86 cross compilers only with `-dFPC_SOFT_FPUX80`. That doesn't
  compile in 3.2.4 (`i386/cpuinfo.pas`), so 3.2.4 on Linux arm64 ships no i386, i8086 or x86_64 targets.
  3.3.1 builds them.
- 3.2.4 on Apple Silicon gets those targets from the x86_64 macOS build, under Rosetta 2: the installer and the
  action fetch it and add `ppcrossx64`, `ppcross386` and `ppcross8086` wrappers when an x86 target is asked for
  (`ROSETTA_X86=1` in `toolchain.conf`).
- 3.2.4 on Windows x64: Windows has no x87 `Extended` either, but FPC can turn it on there
  (`FPC_SUPPORT_X87_TYPES_ON_WIN64`). The build makes an x87 Linux-to-win64 compiler, a win64 RTL with it, and
  then the i386 and i8086 cross compilers for Windows.
- 3.3.1 builds the x86 cross compilers on arm64 hosts with soft x80. Patch 0078 gives `i8086/cpuinfo.pas` the
  branch for hosts without `Extended` that i386 and x86_64 already have. With patch 0455, all three calculate with the
  80 bits of `compiler/real80.pas` there.
- Units store real constants at the compiler's `Extended` size. Windows x64 has none, so its `ppcx64.exe` reads
  them as Double and fails on the 80-bit units of the other x86_64 targets (internal error 200208151). For
  3.3.1 (`SOFT_FPUX80=1`) the build replaces it with a soft-x80 `ppcx64.exe`; win64 output is byte-identical.
  3.2.4 can't build soft x80, so its Windows x64 host ships no x86_64 target but win64.
- Hosts without `Extended` calculate constants for x86 targets in software with all 80 bits (patch 0455, issue #346).
  The last digit of `Exp`, `Ln`, `Sin`, `Cos` and `ArcTan` of a constant depends on the host.
- FPC 3.2 has no Windows arm64 host.

Build details in `targets.tsv`: one SUBARCH per embedded target; i8086 RTLs with `-CX -XXs` (the system unit
overflows a 64 KB code segment otherwise); mips64 needs `PPSUF=mips64`; Solaris uses GNU as (`-Aas`). If a
target's RTL builds but its packages don't, the build ships compiler and RTL (`rtl-only`). i8086-embedded units go
to `units/embedded`, where its compiler looks.

## Install layout

Linux and macOS, under `~/.local/share/fpc-toolchains`:

```
toolchains/3.2.4-rc2+1/      one build in FPC's Unix layout, etc/fpc.cfg written at install
toolchains/3.2.4 -> 3.2.4-rc2+1
bin/fpc-3.2.4                runs that build with -n @<its fpc.cfg>
bin/ppcx64-3.2.4, ...        for `fpc -V3.2.4`
bin/fpc, bin/ppcx64, ...     with --default: that version's driver, and scripts that run its compilers
etc/fpc.cfg                  includes each version's fpc.cfg under #IFDEF VER3_2_4 (no shim's compiler reads it)
```

The compiler looks for `fpc.cfg` in `.`, `~/.fpc.cfg`, then `<exe dir>/../etc`, then `/etc`
(`options.pas`, `check_configfile`). Linux resolves the compiler's own path, so `lib/fpc/etc -> ../../etc`
points it at its build's config. `./fpc.cfg` and `~/.fpc.cfg` still win for plain `fpc`; the installer warns,
and `fpc-<version>` ignores them.

For the same reason a compiler's own directory on Linux is `lib/fpc/<version>/`, not `bin/`. It looks for the
programs it runs (`fpcres`; `wasa`, `wasmtool`, `postw32`, `fpcjres` for some targets) in its own directory, then on
`PATH` (`cfileutl.pas` `FindExe`), and for `fpcres`, the assembler and the linker's programs in `-FD` first
(`comprsrc.pas`, `assemble.pas`, `link.pas`). So the installer links each one a build has from `lib/fpc/<version>/`
to `bin/`, for every installed build at each install, older ones included; without the links a build run by its
path, as `fpc-<version>` runs it, took the first `fpcres` on `PATH`. macOS takes a
compiler's directory from the path it was started by: `bin/` for `fpc-<version>`, where the build has the programs,
but `bin/` of the install root for `fpc -V<version>` and the plain `fpc`, so `bin/ppc<cpu>-<version>` and, for the
default version, `bin/ppc<cpu>` there are scripts that run the compiler by its path in `lib/fpc/<version>/`.
The driver started by a path looks for `ppc<cpu>` in its own directory first; started by name from `PATH`, it
takes the first `ppc<cpu>` on `PATH`, so the install root's `bin/` goes first there. A `bin/ppc<cpu>` that is not
the installer's stays, with a warning. 3.2.x's Rosetta 2 compilers in `rosetta/lib/fpc/<version>/` get the links
too. Windows keeps compilers and programs together in `bin\<host>\`. The smoke row `<host>:fpcres` builds
a program with a resource, with an `fpcres` that fails first on `PATH`, both ways; `fpc-toolchain doctor` reports a
build without the links and the `ln -s` that adds each.

Windows, under `%LOCALAPPDATA%\fpc-toolchains`, uses FPC's Windows layout per build (`bin\<host>\`,
`units\`), a junction per version, `bin\fpc-<version>.cmd` and the helper `bin\fpc-toolchain.ps1`. `fpc -V` isn't
offered there: it needs symlinks.

## Pipeline

`.github/workflows/build.yml`, on a tag or by hand:

| job | runner | does |
|---|---|---|
| source | ubuntu-24.04 | fetch and check the source, source archives |
| binutils | Linux and macOS runners | GNU binutils for each of the six hosts (Windows ones on Linux), cached; wasm-ld from wasi-sdk |
| linux-x86_64 | ubuntu-24.04 | native, every cross target with its units archive, the Windows hosts |
| native | ubuntu-24.04-arm, macos-15, macos-15-intel | native toolchain and its cross compilers |
| verify-posix, verify-windows | all six | install the archives, hello world for every shipped target, with only the shipped binutils; on Windows, the installed `fpc-toolchain.ps1` puts the build on PATH |
| release | ubuntu-24.04 | `check-release.sh`: every host archive, every units archive, sources, sums; on a tag, a draft release |
| action-test | all six | the action from the checkout: install, run, cross-compile, the other version next to it, cache hit; an entry from a workspace on another drive (windows-latest) |
| publish | ubuntu-24.04 | on a tag: publish the draft |
| smoke | the version's hosts | on a tag: `smoke.yml` on the published release |

Artifacts are split by who needs them: `host-<host>`, `units-tar`, `units-zip` and `src-*`. A verify job downloads
its host archive and the units in its format, and a dry run's action test only `act-<host>` (host archive, one
units archive, `SHA256SUMS`). The release job takes all of them.

A run by hand is a dry run: build 0, nothing published. Its `other-run` input names a dry run of the other
version, so the action test installs both side by side before either is released. `ci.yml` lints and checks
both versions' source trees on every push.

Notes:

- Bootstrap: official FPC 3.2.2 binaries, sha256-pinned in `bootstrap.sh`.
  On aarch64 they pass or return a set of 9 to 15 bytes in one register and drop the rest, so the 3.3.1
  compiler sources neither pass such a set by value or by const nor return one (patch 0147).
  The native step fails unless the compiler cycle reports ppc2 and ppc3 equal: when ppc1, which the bootstrap
  builds, compiles the compiler differently from ppc2, `make cycle` only adds a stage, and such a miscompiled ppc1
  had shown only as an intermittent internal error.
- Windows hosts are built on Linux (`make all OS_TARGET=win64 BUILDFULLNATIVE=1`, `make install UNIXHier=`).
  It's the only way to get an aarch64-win64 compiler, and it needs no Windows bootstrap.
- Smoke gates (`check-smoke.sh`): no compile or run failure, internal and binutils targets must link, and
  `SMOKE_REQUIRE_RUN` targets must run (3.3.1: `wasm32-wasip1` under wasmtime). Each check program
  `scripts/smoke-<name>.pas` is also built for the targets in its `SMOKE_<NAME>` (`toolchain.conf`), with the
  options of its `{ %OPT=... }` first line, wherever their hello world links, and run wherever their hello world
  runs (row `<target>:<name>`, which must print `<name> ok`); each check compile is stopped after 300 s and each
  run after 120 s, so a compiler or program that never finishes fails its row. Only the first compile searches
  `scripts/smoke-<name>/` for companion units. The second compile must use their PPUs.
  3.3.1 has these: `nestinl` (aarch64
  and mips), a nested inline routine reading its parent's stack-passed parameters (patch 0144); `testsize` (x86_64
  and i386, at `-O1`), a test of a counter's low byte right after its increment (patch 0145) and a stored 32-bit value
  that keeps its zero extension (patch 0190); `inlexit` (x86_64
  and i386, at `-O2`), an exit taken before an inlined routine, also in a finally block, is given the function
  result (patch 0146); `clib` (wasm32-wasip1, with `-Xe`), a program that the shipped wasm-ld links against the
  shipped wasi-libc through `wasilibc`, which calls C functions, starts its heap above the data and the stack,
  shares it with C's malloc and ends with output that only the flush of C's stdout writes (patches 0148-0151);
  `wasmexn` (wasm32-wasip1, with `-CTwasmexceptions -Xe`), a program built against the native `exnref` exception
  units and `wasilibc`, checking cross-procedure raise/catch, `try..finally` unwinding, `__stack_pointer` restoration
  across caught exceptions in a loop and across C `qsort` callbacks, C stdio flushing, and `goto`+`br_table` inside
  and around `try..except`/`try..finally` under wasmtime (patches 0152-0155); `wasmgoto` (wasm32-wasip1, with
  `-O4 -Xe`), selective `wasm32` `goto` lowering and `br_table` in procedures with labels across forward cascades,
  single-loop cascades, multi-backward state machines, and `try..except`/`try..finally` (patch 0155); `dfaexc`
  (x86_64 and aarch64 Linux and macOS, at `-O3`), a repeat loop around try..finally with an exit inside, and an out
  parameter that a condition defines and a finally block reads, whose node DFA finishes (patches 0103 and 0119);
  `aoptbit` (aarch64 Linux, macOS and Windows, at `-O2`), an `and`/`cmp ..., #0` pair before a `tai_marker` node at
  the end of a `try` block or managed-local procedure whose peephole pass skips non-instruction nodes (patch 0156);
  `a64flags` (aarch64 Linux, macOS and Windows, at `-O3`), an `and`/`cmp ..., #0` pair with another comparison in
  between, whose `cmp` the peephole pass keeps (patch 0157); `tlsarr` (wasm32-wasip1threads, linked only),
  elements of threadvar arrays reached through a variable index (patch 0158, issue #54); `tlssect` (x86_64, i386 and
  arm Linux), a program that compiles only if the compiler keeps threadvars in TLS sections, as the shipped units do,
  whatever host it runs on (issue #121); `wasipath` (wasm32-wasip1),
  `ExpandFileName` of rooted paths and of names below rooted, relative and drive base paths (patch 0171);
  `wasidrive` (wasm32-wasip1), files read by relative and full names below directories that the host names `C:/smoke`,
  `E:\smoke\` and `D:`, and `ExpandFileName` of paths with a drive (patch 0180, issue #85); `intfinfo`
  (wasm32-wasip1), calls of the methods of CORBA and generic interfaces with type information through `Rtti` and through
  the hidden class that the compiler writes (patch 0345, issues #223 and #232); `recpromo`
  (x86_64 and aarch64 Linux and macOS, at `-O3`), a while loop around a 32-branch `if .. else if` chain whose record
  field promotion finishes (patch 0159); `threadmgr` (aarch64 and x86_64 macOS), `libsystem_pthread` loaded under
  the path the thread manager opens, and a thread with threadvars, a critical section held across threads, RTL
  events, a name it reads back and a timed wait (patches 0160-0161); `unusedpara` (aarch64 Linux, macOS and
  Windows, at `-O2`), a nested function whose unused `$parentfp` is skipped returning a record in registers that is
  stored to a stack slot needing an address register (patch 0162, issue #62); `consttemp` (x86_64, i386 and
  aarch64 Linux and aarch64 and x86_64 macOS, at `-O2`), loops that synchronise no register temps reading a
  threadvar and, with NOREGVAR, a global array through the address CONSTS keeps in a temp (patches 0163-0164, issue
  #57). The last checks are `errnostr` (aarch64 and x86_64 macOS), `attr` (all six hosts, i386 Linux and
  Win32), `autounit` (all six hosts), `mul32to64` (aarch64 Linux, macOS and Windows, arm Linux, i386 Linux and Win32,
  at `-O3`), `strength`, `constprop`, `optvalue` and `peephole` (all six hosts, i386 Linux and Win32, arm Linux, at
  `-O3`), `relro` (x86_64, arm and aarch64 Linux, with `-Cg`), `hostthread` (all six hosts and Win32), `atomic` (all
  six hosts and Win32), `rtlevent` (x86_64 and aarch64 Linux), `semwait` (x86_64 and aarch64 Linux
  and macOS), `a64calls` (aarch64 Linux and Windows, at
  `-O2`), `cpuname` (aarch64 Linux, macOS and Windows, with `-Cparmv8.1-a-lse`), `stackcheck` (x86_64
  and aarch64 Linux and macOS, with `-Ct`), `stackwalk` (x86_64, i386, aarch64, arm, big-endian PowerPC64 and 64-bit
  RISC-V Linux, and macOS), `raisenomem` (x86_64, i386, aarch64 and arm Linux, wasm32-wasip1, macOS and Windows),
  `bigframe` (x86_64 and
  aarch64 Windows and Win32, at `-O2`), `noreturn` (all six hosts and Win32, at `-O2`), `keepxmm` (x86_64 Windows, at
  `-O2`), `retaddr` (x86_64 Linux, macOS and Windows, i386 Linux and Win32, mips, mipsel, 32-bit sparc and m68k
  Linux), `rtticall` and `rttiprop` (x86_64 Windows, i386 Linux and Win32, and wasm32-wasip1), `onefield`
  (wasm32-wasip1, and aarch64 Linux, macOS and Windows, at `-O2`), `exceptexpr`, `withanon` and
  `genexpr` (x86_64 and aarch64 Linux and macOS), `inneranon` (the same, at `-O2`), `fpargs` (64-bit RISC-V and
  LoongArch Linux, at `-O2`),
  `variantrec` (thirteen targets of Linux, macOS, Windows and WASI, at `-O3`), `cargs` (32-bit and big-endian 64-bit
  PowerPC, 32-bit ARM, MIPS, SPARC64, m68k, 64-bit RISC-V and LoongArch, x86_64 and aarch64 Linux, x86_64 and aarch64
  macOS and aarch64 Windows, at `-O2`), `rttialign` (32-bit ARM, MIPS,
  SPARC64, big-endian PowerPC64, m68k and x86_64 Linux), `dynstart` (SPARC64 Linux), `zeroext` (MIPS, SPARC64 and
  big-endian PowerPC64 Linux, at `-O2`), `elemreg` (eighteen targets of Linux, macOS, Windows and WASI, at `-O3`),
  `keepvalue` (x86_64 Linux, macOS and Windows, at `-O2`), `keepavx` (the same, i386 Linux and Win32, with
  `-CfAVX`), `ssemove` (the same targets, at `-O2`), `ssethread` (Win32 and x86_64 Windows, at `-O2`),
  `shland` and `andconst` (the targets of `ssemove`, at `-O2`), `bitjump` (the same, at `-O1`), `bitfirst` (the
  same, at `-O2`), `andself` (x86_64 Linux, macOS and Windows, at `-O2` with `-CpCOREAVX2`),
  `notsmall` (wasm32-wasip1, at `-O2`), `emptyset` and `calcconst` (thirteen targets of Linux, macOS, Windows and
  WASI, at `-O2` and `-O3`), `crossvalue` (ARM, MIPS, PowerPC, SPARC, m68k, LoongArch and 64-bit
  RISC-V Linux, and wasm32-wasip1, at `-O4`), `isomod` (fourteen targets of Linux, macOS, Windows and WASI, at `-O2`),
  `arith` and `quotuse` (nineteen targets of all of them, at `-O2`), `toarray` (nine targets of Linux, macOS and
  Windows, at `-O2`),
  `cexit` (x86_64 and aarch64 Linux and macOS, and arm Linux under QEMU), `classvar` (x86_64, aarch64, arm and i386 Linux), `tlspic` (the same, with `-Cg`), `fputype` (arm Linux, at `-O2`),
  `edge64` (both MIPS), and `fficall`, `fficdecl` and `ffiprop` (x86_64 and aarch64 macOS, whose SDK has `libffi`).
  `errnostr` checks that `StrError` and `SysErrorMessage` return `Illegal byte sequence` for `EILSEQ` (patch 0166,
  issue #64). `attr` specializes a generic from `attrtypes.ppu` and reads `High(QWord)` from the attribute and its
  raw argument table (patches 0167 and 0168). `autounit` names two units that use each other with `-Fa`, first without
  and then with their PPUs (patch 0203, issue #120). `mul32to64` computes a 64-bit product beside the 32-bit product of
  the same operands, and 64-bit products of a loop counter (patches 0169 and 0170, issues #77, #78 and #81). `strength`
  counts how often a loop evaluates its start value, provokes range and overflow errors in loops, runs loops that must
  not raise one, and changes a factor in the loop that uses it or in its bound (patches 0172 to 0174,
  issues #79, #80 and #83). `constprop` changes a variable that was just set to a constant, through another name and
  in a routine that a loop calls (patches 0175 and 0176, issue #84). `optvalue` changes what was passed to an inlined
  routine's value parameter and the parameter itself, adds values that a loop left in registers, folds a `not`,
  writes loaded values back, increments a field that a loop has just set, assigns a function's result to a variable
  that is its argument too, counts in an inlined routine's local with an `Initialize` operator, counts a field down
  in a loop whose condition reads it and raises what a loop before the `raise` computed. It also stores behind a
  condition, counts down past 0, copies through a pointer into the variable it points to, reads a set in a record,
  compares the low byte of a word, passes calls as arguments and adds an integer to a `Currency`. In routines with more
  variables than registers it changes one of two copies of a value, assigns a parameter to a variable that is set
  before, and changes a small parameter on the stack (patches 0181 to 0187, 0202, 0219, 0239, 0247, 0248, 0250, 0252,
  0254, 0261, 0294, 0295, 0331, 0333 and 0334, issues #87 to #90, #92, #94, #95, #115, #127, #150, #206, #209 and #213).
  `peephole` runs short functions whose registers, extensions, carries and stores the peephole optimizers got wrong,
  shifts a 64-bit value by 32, multiplies by a known -1, subtracts from an unsigned 0, compares `A and constant` with
  0, leaves the errors of known values to run time and adds to a shifted value, shifts under a condition and uses an
  extended value twice, tests bits of a field whose address was copied, and assigns a `LongWord` to a 64-bit variable
  under a condition and the same constant under two conditions and in both branches of one. It also changes a pointer
  in one branch that the other one reads through (patches 0188 to 0200, 0220, 0233, 0322, 0324, 0332 and 0335, issues
  #102 to #111, #128, #148, #199, #202, #207 and #214). `relro` checks that a program cannot write to the method tables
  of its own classes and of the RTL's (patches 0205, 0207 and 0212, issue #117).
  `hostthread` checks that a program is single-threaded until it calls `InitMultiThreading`, and that threads of the
  operating system can use the RTL after it (patches 0215 and 0218, issue #118).
  `stackcheck` checks that a program with `-Ct` reports that its main thread's stack is full (patch 0222, issue #135).
  `atomic` checks the results of the atomic functions, and that they order the memory accesses around them for
  two threads (patch 0223, issue #131). `rtlevent` checks that a wait for an RTL event with a timeout sleeps on the
  monotonic clock (patch 0347, issue #208). `semwait` waits with a timeout for a semaphore, a mutex and an event
  (patches 0364 to 0366, issue #248).
  `a64calls` calls a leaf routine that saves registers from one that checks its variables afterwards, and
  `safecall` functions as a C program declares them (patches 0224 and 0225, issues #132 and #133). `cpuname` checks that
  a `-` before a processor feature takes it away (patch 0226, issue #134).
  `bigframe` checks that routines with 9, 20 and 40 KB of local variables report a stack overflow on 25 threads and the
  main one, and that the caller's registers survive it (patches 0228 and 0229, issue #139). `noreturn` checks the same
  for exceptions that leave routines declared `noreturn`, and that one from a unit's finalization reaches the handler
  for unhandled exceptions (patch 0230, issue #140). `keepxmm` checks that a routine keeps all 128 bits of its caller's
  `xmm6` to `xmm15` (patch 0296, issue #153). `retaddr` checks that functions with a C calling convention return the
  address of a result that is in memory, without optimization and at `-O1` to `-O4` (patches 0297 and 0299,
  issues #155 and #157). `rtticall` calls compiled routines with the `Rtti` unit and makes routines with it that
  compiled code calls, for values of 65 types, 64 in 3.2.4, and counts the references of strings (patches
  0298 and 0301, issues #156 and #162). `rttiprop` reads and writes properties with it, `Currency` values with all
  their digits among them, and gives its callbacks open arrays, untyped parameters and values of other types (patch
  0302, issue #163). `onefield` passes records of one value, such as a one-element array of `Double` (patches
  0300, 0305 and 0306, issues #161, #168 and #169). `exceptexpr` uses specialized routines and anonymous functions in
  `except` blocks (patch 0303, issue #164). `withanon` uses the members of a `with` statement in anonymous functions
  (patch 0304, issue #166). `genexpr` uses generics with their type arguments at every place of an expression in mode
  Delphi, also in a `with` statement, and compares names that a generic also has (patch 0336, issue #215). `fficall` and `ffiprop` are the programs of `rtticall` and `rttiprop` with `ffi.manager`,
  which makes the calls with `libffi`, and `fficdecl` is `fficall` with the convention `cdecl` (patch 0307, issue #165).
  `inneranon` uses the variables of a routine in named routines inside its anonymous functions (patch 0308, issue
  #170). `fpargs` passes floating-point numbers and records of them in the registers of the C ABI (patch 0309, issue
  #171). `variantrec` uses records with variants whose type is from a unit, in loops and as parameters (patch 0310,
  issue #173). `cargs` passes numbers and records on the stack and returns small ones, as the C ABIs say, and uses the
  numbers of a packed record; it also checks that a call leaves nothing on the stack (patches 0311, 0315, 0316, 0318,
  0327, 0341 and 0343, issues #174, #177, #178, #183, #204, #228 and #230). `rttialign` reads
  the managed fields of records, the parameter types of method types, the length of short strings, the kind of
  `Currency` types, the properties of a class and the methods of a record without fields (patches 0312 and 0319, issues
  #172 and #187). `dynstart` checks that a program that starts through a dynamic linker stores the linker's exit routine
  (patch 0313, issue #175). `elemreg` writes to the elements of small arrays, alone, in records and in loops, and to
  parts of objects, short strings and records of three bytes (patch 0314, issues #176 and #191). `keepvalue` uses a
  double after it became the single again that it was made from, and `keepavx` does so in code for AVX (patch 0346,
  issue #238). `ssemove` and `ssethread` keep numbers in SSE registers across calls that the compiler adds: the one that
  copies a larger record and the one that looks up a thread variable (patch 0348, issue #242). `shland`
  shifts numbers to the left and clears bits with `and` (patch 0349, issue #243), and `andconst` does
  so with two `and` after each other, before a comparison and between two shifts (patches 0350 and 0353, issue #244).
  `bitjump` and `bitfirst` test bits of a number in two conditions in a row (patch 0351, issue #245). `andself` computes
  `N and not N` with an instruction that reads `N` twice (patch 0352, issue #246). `notsmall` uses `not` of small
  numbers (patch 0354, issue #247). `emptyset` asks inlined routines whether an element is in `[]` (patch 0355,
  issue #252), and `calcconst` calculates with `A and 0`, `A - A` and similar (patch 0356, issue #251).
  `crossvalue` has short routines that were compiled wrongly on other processors (patches 0357 to 0363, 0389, 0390
  and 0430, issues #239, #254, #261 and #294).
  `isomod` counts how often `mod` calls a function with the mode switch `isomod`, divides
  by a type without negative numbers, and calculates `mod` of `Currency` numbers (patches 0391 and 0412, issues #262,
  #269 and #272).
  `arith` divides and shifts numbers near the ends of their types (patches 0395 to 0397, issues #265, #267 and #270),
  does each operation with overflow checks (patches 0398 to 0405 and 0418, issues #75, #266 and #299), compares numbers of
  types without negative ones (patch 0406, issue #269), loads constants (patch 0407, issue #271), divides `Currency` numbers
  (patch 0412, issue #272), converts a checked calculation to `LongInt` (patch 0413, issue #291), and divides by 1 and
  -1 (patches 0414 and 0415, issues #273 and #296). It also multiplies whole numbers converted to `Currency` (patches
  0416 and 0417, issue #298), uses a 32-bit quotient and a shifted number in a register of 64 bits (patches 0419 to
  0421, issues #292, #293 and #305), and negates a `Double` after an overflow (patch 0426, issue #306). It subtracts
  constants with fast math (patch 0423, issue #302), converts a `Single` to `Currency` (patch 0424, issue #303),
  multiplies `Currency` numbers (patch 0425, issue #304), and divides by a 0 in the source (patch 0427, issue #308).
  With overflow checks it calculates `-N - 1` (patch 0428, issue #300). It squares `N mod 1` (patch 0429, issue #301).
  It calculates with numbers of a range that needs 64 bits (patches 0431 and 0432, issues #297 and #312),
  and with constants at the ends of `Int64` (patch 0433, issue #307).
  It calculates with known amounts of `Currency` in `inline` functions (patch 0434, issue #308).
  It negates quotients that constant propagation finds (patch 0438 and 3.2.4's patch 0068, issue #319),
  and a `Double` after a division by 0 (patch 0439 and 3.2.4's patch 0069, issue #320). It compares `Abs` of `Currency`
  numbers with amounts (patch 0440, issue #318), divides an amount by a
  `Single` (patch 0441, issue #325), and looks at the types of calculated constants (patch 0442, issue #321).
  It adds a negative constant to a `QWord` constant (patch 0443, issue #329), and calculates with
  `Double` constants whose exact result is almost halfway between two of them (patch 0444, issue #334).
  It compares numbers in the source, and the same read by `Val`, with the nearest `Double` and `Single` (patch 0445,
  issue #338), and reads large numbers into an `Extended` (patch 0449, issue #350). It looks at the sign of the minus of
  a `Double` 0 (patch 0446, issue #340).
  It adds 0 to a negated `Currency` with overflow checks (patch 0436, issue #316).
  `quotuse` converts, adds, multiplies, compares and divides quotients and remainders
  ([above](#calculations-to-check-before-a-tag)). `toarray` copies collections into arrays when their enumerator
  cannot be made (patch 0408 and 3.2.4's patch 0056, issue #268). `cexit` prints from a function that C's `atexit`
  calls when the program ends (patch 0409 and 3.2.4's patch 0057, issue #283). `stackwalk` raises an exception and
  takes backtraces on a stack of its own, whose first frame points to that stack's end or last word
  (patch 0410 and 3.2.4's patch 0058, issue #287), and writes one for a handle that is not valid (patch 0437, issue
  #323). `raisenomem` raises exceptions while it refuses memory (patch 0435
  and 3.2.4's patch 0065, issue #309).
  `zeroext` stores numbers that are cut to 8 or 16 bits (patch 0317, issue #182). `copysize` copies records of many sizes with `-O2 -Os`, passes and returns packed
  records at odd addresses, and stores and reads numbers there (patch 0329 and 3.2.4's patches 0037, 0041 and 0042,
  issues #196, #210 and #212). `classvar` passes and returns records with a class variable, and counts the calls of such
  a variable's management operators (3.2.4's patches 0031 and 0033, issues #185 and #192). `fputype` calculates in
  software after `{$FPUTYPE}`, and adds two numbers in assembler code (patch 0448, issue #345). `tlspic` counts in the thread
  variables of a program and a unit (patch 0339, issue #220). `edge64` lets the linker put `Int64` variables across
  places where the high part of an address changes on MIPS (patch 0340 and 3.2.4's patch 0045, issue #221).
  The host row `<host>:quotedpath`, on the hosts a build lists in `SMOKE_QUOTEDPATH` (3.3.1 and 3.2.4: x86_64 and
  aarch64 Linux and macOS), builds a unit and a program into a directory whose name holds a single quote and a space,
  by default, with `-ap` and with `-s` and its `ppas.sh`, and runs the program (3.3.1's patch 0165, issue #63;
  3.2.4's patch 0005, issue #70).
  The host row `<host>:repeatable`, on the hosts a build lists in `SMOKE_REPEATABLE` (3.3.1: `x86_64-linux`), compiles
  a unit for `x86_64-linux`, `x86_64-win64` and `i386-win32`, as far as they are installed. It does so normally and
  under a `ptrace` helper that places the compiler's memory at addresses whose low half looks like a register number.
  The object files must be identical, and a program linked with the host's normal one must run. The row also fails
  where `ptrace` is refused or none of the memory could be placed (3.3.1's patch 0201, issue #97).
  The host row `<host>:library`, on the hosts a build lists in `SMOKE_LIBRARY` (3.3.1: all six, and Win32 on x64),
  builds a shared library at `-O2`, at `-O2` with stack checking (`-Ct`), at `-O4` with line information and, except on
  Windows, at `-O1` and on Linux with the GNU assembler and with the link left to a script (`-s`), and a C program with
  the host's C compiler, `clang` on Windows (`scripts/smoke-library/`). The program loads, calls and unloads the library
  again and again, from threads of its own too. The row fails when the host's floating-point control registers change,
  the library's finalization does not run, its thread keys or its memory do not come back, a string that threads share
  gets a wrong reference count, a thread's first call fails, a stack overflow is not reported or one is reported that is
  none, a routine computes something else with thread variables than with other variables, a record comes back wrong or
  without its address, a raise or a backtrace fails on a coroutine's stack or, on Linux, the library has text
  relocations. On x86_64 Linux the row also fails when a loop
  over thread variables calls `__tls_get_addr`, when a thread's first use changes a register, fails under a signal or
  has no frame information, when a library that exports a thread variable does not work, when the library takes more
  than 256 bytes of the C library's thread-local storage, or when the memory of its thread variables does not come back
  or has old values (3.3.1's patches 0204 to 0218, 0221, 0222, 0297, 0320 and 0410, issues #117 to #119, #129, #155,
  #189 and #287). On Windows, `-Ct` adds no checks: the system finds an overflow at the stack's guard page.
  The host row `<host>:libexit`, on the hosts a build lists in `SMOKE_LIBEXIT` (3.3.1 and 3.2.4: x86_64 and aarch64
  Linux), builds a library that gives a handler to C's `atexit` and a C program that loads and unloads it
  (`scripts/smoke-libexit/`). The library is linked by the compiler and by a script (`-s`), but first with a
  stand-in for the `crtbegin.o` of GCC 7.5 in front on the library path, which the compiler must not take. The row fails
  when the handler does not run as the library is unloaded or, with 3.3.1, when the library has text relocations
  (3.3.1's patch 0338, 3.2.4's patch 0044, issue #219). Without the patch it fails on aarch64.
  The row `arm-linux:tlslib`, with `--emulators` on Linux hosts when a build lists the target in `SMOKE_TLSLIB` (3.3.1
  only), builds a library that has thread variables and a program that loads it (`scripts/smoke-tlslib/`), without and
  with `-Cg`, and as Thumb code when `SMOKE_THUMB` lists the target (patches 0367 and 0368, issue #258), and runs them
  under QEMU. The row fails when the library cannot be loaded, a variable has a wrong value in one of two threads
  (3.3.1's patch 0339, issue #220), or code with `-Cg` has an absolute address. It needs `readelf`, the C library and
  `libgcc_s` of the target, Ubuntu's packages `libc6-dev-armel-cross` and `libgcc-s1-armel-cross`, and fails without
  them.
  The rows `riscv64-linux:libinit` and `loongarch64-linux:libinit`, with `--emulators` on Linux hosts when a build lists
  the target in `SMOKE_LIBINIT` (3.3.1 only), build a library and a program that loads it (`scripts/smoke-libinit/`)
  and run them under QEMU. The row fails when the library's initialization or finalization does not run exactly once, as
  the library is unloaded or as the program ends, or when the library has an entry `DT_INIT` or `DT_FINI`, which musl
  would call too (patch 0422, issue #288). It needs the C library of the target, Ubuntu's packages
  `libc6-dev-riscv64-cross` and `libc6-dev-loong64-cross`, and fails without it.
  The row `arm-linux:thumb1`, with `--emulators` on Linux hosts when a build lists the target in `SMOKE_THUMB1` (3.3.1
  only), builds programs as Thumb code for `ARMV4T`, `ARMV5TE`, `ARMV6Z` and `ARMV6M`, processors before Thumb-2, with
  `-O-`, `-O2` and `-O3`, and runs them under QEMU (`scripts/smoke-thumb1/`, and four programs that have a row of
  their own). They also run as ARM code for `ARMV4T` and as Thumb-2 code for `ARMV7A` and `ARMV7R`. Except for these
  three and `ARMV6M`, the row also loads a library built with `-Cg`. The row fails when a number is wrong, the code does
  not assemble, a call does not come back or the library's code has an absolute address (3.3.1's patches 0369 to 0378,
  0380 to 0388, 0392 to 0394 and 0405, issues #259, #262, #263 and #266). It needs `readelf` and
  `libc6-dev-armel-cross`, and fails without them.
  The host row `<host>:crecord`, on the hosts a build lists in `SMOKE_CRECORD` (3.3.1 and 3.2.4: x86_64 and aarch64
  Linux and macOS), builds a C file with the host's C compiler and a Pascal program with it (`scripts/smoke-crecord/`).
  The two pass 25 types of records to each other by value, in registers, in the last register and on the stack, with
  numbers of one and two bytes between them. On macOS the program does the same through the `Rtti` unit and
  `ffi.manager`. The row fails when an argument arrives wrong (3.3.1's patch 0321, 3.2.4's patch 0036, issue #197).
  The host row `<host>:frameinfo`, on the hosts a build lists in `SMOKE_FRAMEINFO` (3.3.1 and 3.2.4: `x86_64-linux`),
  builds a program with `-g` for x86_64 and i386, follows the stack pointer through its routines, for x86_64 also
  through those of the RTL, in the output of `objdump`, and compares the places of the caller's frame and registers with
  `.debug_frame` as `readelf` prints it
  (3.3.1's patches 0325 and 0326, 3.2.4's patch 0038, issues #194 and #200).
  The host row `<host>:soname`, on the hosts a build lists in `SMOKE_SONAME` (3.3.1 and 3.2.4: x86_64 and aarch64
  Linux), builds a shared library whose file name has 83 characters. The row fails when the soname that `readelf` shows
  is not that name (3.3.1's patch 0227, 3.2.4's patch 0008, issue #130).
  The host row `<host>:genheader`, on the hosts a build lists in `SMOKE_GENHEADER` (3.3.1: x86_64 and aarch64 Linux),
  compiles a unit with a generic function and a program that uses it into 60 directories. The row fails when one of the
  compiles does (3.3.1's patch 0344, issue #231).
  3.2.4 has `inlexit` (patch 0003), which also checks that a constructor whose `NewInstance` returns nil returns nil,
  `nestinl` (patch 0004), `atomic` (patch 0007), `stackcheck` (patch 0009), `bigframe` (patches 0010 and 0011),
  `keepxmm` (patch 0012), `retaddr` (patches 0013 and 0016), `rtticall` (patches 0014 and 0015, issues #159 and #156),
  `rttiprop` (patch 0017), `exceptexpr` (patch 0018), `onefield` (patches 0020, 0034 and 0035), `variantrec`
  (patch 0022), `cargs` (patches 0023, 0026, 0027, 0029, 0039 and 0046), `rttialign` (patches 0024 and 0030), `dynstart`
  (patch 0025), `zeroext` (patch 0028), `elemreg` (patch 0032), `classvar` (patches 0031 and 0033), `copysize`
  (patches 0037, 0041 and 0042), `edge64` (patch 0045), `genexpr` (patch 0043), `crossvalue`
  (patches 0049 to 0051), `arith` (patches 0053 to 0055 and 0060 to 0063), `toarray` (patch 0056), `cexit`
  (patch 0057), `stackwalk` (patch 0058), `raisenomem` (patch 0065), `heapmark` (patch 0067, issue #331), which frees
  blocks whose checksum in `heaptrc` is the mark of a released block, once and twice, and `fficall`, `fficdecl` and `ffiprop` (patches 0019 and 0021, issues #167 and #165). A program that needs the C library, such as
  `atomic`, says so in its first line, `{ %NEEDLIBC }`: a build has none for its Linux targets, so of those the program
  is built for the host's own only. `cexit` has a row for arm-linux too, which fails without QEMU and Ubuntu's package
  `libc6-dev-armel-cross`.
  Such a row fails on any compile, link or run failure, whatever the target's class, and the host's own target fails when
  its row is missing or did not run.
- `smoke.yml` installs published releases from their public URLs, next to the other version's newest release,
  after each release (`build.yml` runs it), weekly and on demand.

## The GitHub Action

`action.yml` is a composite action around `scripts/action.sh`. The work is shell and the installers already
exist, so a JavaScript action would add a bundle and a Node runtime without removing any shell. Caching
uses `actions/cache` as a step.

1. **resolve**: take `version` (else `toolchain.lock`), map the runner to a host, check every requested target
   against that version's `targets.tsv`, pick the release (a pinned build, else the newest of that version),
   compute the cache key (repository, tag, host, sorted targets, the `SHA256SUMS` of `archives` when given, the
   installers, and the workspace). A dry run's build is tagged `<version>-b0` like every other dry run of that version, so its
   `SHA256SUMS` tell the builds apart.
2. **cache**: `actions/cache` on the install directory, which sits in the runner tool cache
   (`$RUNNER_TOOL_CACHE/fpc-toolchain/<tag>/<host>-<hash>`, the hash of the targets, of the `SHA256SUMS` of
   `archives` when given, and of `install.sh` and `install.ps1`). Self-hosted runners keep it across jobs. An install
   is what the installers wrote, `fpc.cfg` included, so an action whose installers changed installs afresh: one that
   restored the older install would use a toolchain the older installer configured, such as a `fpc.cfg` without the
   wasi-sdk sysroot's library paths. `actions/cache` stores that directory relative
   to the workspace (absolute only when it is on another drive) and restores it relative to the restoring job's
   workspace, so an entry lands in the install directory only for the workspace that saved it. A Windows runner
   with its workspace on `D:` restored an entry saved from a `C:` workspace to `D:\hostedtoolcache`; with the
   workspace in the key, it no longer finds that entry.
3. **install**: unless the directory is complete, download the assets with `gh release download` and install
   them with `install.sh` or `install.ps1`, which check `SHA256SUMS`. Then check `fpc -iW` and set PATH.
   `cache-hit` is true when the directory was already complete, whether `actions/cache` or the runner tool cache
   filled it, so it is true only when this step used the cached toolchain.
4. **sysroots** (optional): `fpc-sysroot.sh`, cached the same way.

The action commit is independent of the toolchains: every published release tag has passed the action test on
every runner, so workflows pin `uses:` to a release tag's full commit SHA (with the tag in a trailing comment)
rather than a moving branch. The toolchain build comes from `version`. Using the action twice installs two
versions side by side, each in its own directory with its own cache entry.

## Licences

The scripts and docs are Unlicense or MIT, the user's choice. FPC keeps its own licences: the compiler is GPL 2.0 or
later, the RTL and packages are LGPL with the static-linking exception (`rtl/COPYING.FPC`). The patches keep the
licence of the files they change. GNU binutils is GPL 3.0 or later; releases carry its source next to FPC's complete
corresponding source. wasm-ld and the wasm32-wasip1 sysroot are wasi-sdk's builds: LLVM (lld, libc++, libc++abi,
libunwind, compiler-rt) is Apache 2.0 with LLVM exceptions, wasi-libc is Apache 2.0 with LLVM exceptions, Apache 2.0
or MIT with parts under MIT (musl) and BSD licences (cloudlibc, musl-fts), and libedit, which wasm-ld's libLLVM loads
where wasi-sdk built it (all Unix hosts but x86_64 macOS), is BSD 3-clause; the texts, from `licenses/wasi-sdk/`, go
with them (`cross/share/wasi-sdk/licenses`, `wasi-sysroot/licenses`). No emulator, and no other SDK or sysroot, is
redistributed.
