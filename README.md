# fpc-toolchain

Free Pascal 3.2.4 and 3.3.1 for Linux, macOS and Windows, with every cross compiler each host can build from free tools. Both versions install side by side, next to any other FPC on the machine, and as a GitHub Action they cache themselves between runs.

- **3.2.4**: release candidate 2, with two fcl-process fixes and our fixes of wrong code, calls of C functions,
  stack overflows on Windows, the `Rtti` unit and more, which
  [the list of its patches](versions/3.2.4/patches/README.md) describes.
- **3.3.1**: trunk, with our compiler and wasm32 fixes. On Linux x86_64, i386 and arm, threadvars live in ELF TLS
  sections instead of being looked up through `pthread_getspecific`. On x86_64, the optimiser has more loop
  optimisations and an SLP vectoriser at `-O4`, and outside Windows register variables in procedures with exception
  handling. wasm32-wasip1 ships both default branchful units and native WebAssembly exception (`exnref`) units
  selected with `-CTwasmexceptions`, and links C libraries through wasm-ld, which ships with every host, against
  wasi-libc, libc++ and compiler-rt from wasi-sdk (see [WebAssembly: native exceptions and C libraries](#webassembly-native-exceptions-and-c-libraries)).

## GitHub Actions

```yaml
- uses: frostney/fpc-toolchain@615e0f1dade0e24941271a1f57115b6b2caad5e2 # 3.3.1-b14
  with:
    version: 3.2.4
    targets: x86_64-win64,aarch64-linux   # optional, default: native only
- run: fpc hello.pas   # or fpc-3.2.4 hello.pas
```

Use it twice for both versions; `fpc-3.2.4` and `fpc-3.3.1` then both work, and plain `fpc` is the last one:

```yaml
- uses: frostney/fpc-toolchain@615e0f1dade0e24941271a1f57115b6b2caad5e2 # 3.3.1-b14
  with: { version: 3.2.4 }
- uses: frostney/fpc-toolchain@615e0f1dade0e24941271a1f57115b6b2caad5e2 # 3.3.1-b14
  with: { version: 3.3.1, targets: wasm32-wasip1 }
- run: fpc-3.2.4 hello.pas && fpc-3.3.1 -Pwasm32 -Twasip1 hello.pas
```

Pin the action to a full commit SHA rather than a moving branch so your workflow changes only in a commit of its own. To update the action, take a newer release tag's commit and update the SHA and trailing comment.

Which commit of the action runs is separate from `version:`, which picks the FPC toolchain build to install: `version: 3.2.4` takes the newest 3.2.4 build, `version: 3.2.4-rc2-b1` pins one, and without `version` the action reads `toolchain.lock`. Inputs and outputs are under [Reference](#reference).

## Install locally

```sh
curl -fsSLO https://raw.githubusercontent.com/frostney/fpc-toolchain/main/scripts/install.sh
sh install.sh 3.2.4-rc2-b1 --targets x86_64-win64,aarch64-linux
export PATH="$HOME/.local/share/fpc-toolchains/bin:$PATH"
```

```powershell
iwr https://raw.githubusercontent.com/frostney/fpc-toolchain/main/scripts/install.ps1 -OutFile install.ps1
./install.ps1 -Identity '3.2.4-rc2-b1' -Targets x86_64-win64
```

Run it again with another build to add it. Each build has its own directory. On Linux, `install.sh` needs `xz` (package `xz-utils` on Debian and Ubuntu).

## Pick a version

- `fpc-3.2.4 hello.pas` uses that build and only its own `fpc.cfg`.
- `fpc -V3.3.1 hello.pas` is FPC's own switch. It works with any `fpc` once the install `bin/` is on PATH (not on Windows).
- `eval "$(fpc-toolchain env 3.2.4)"` puts that build first on PATH, for build scripts and `instantfpc`. In PowerShell: `Invoke-Expression (& fpc-toolchain.ps1 env 3.2.4)`. The Windows builds up to 3.2.4-rc2-b4 and 3.3.1-b19 lack this helper.

## Targets

| host | 3.2.4 | 3.3.1 |
|---|---|---|
| Linux x86_64 (`x86_64-linux`) | 51 | 68 |
| Linux arm64 (`aarch64-linux`) | 23 | 68 |
| macOS arm64 (`aarch64-darwin`) | 51 | 68 |
| macOS x86_64 (`x86_64-darwin`) | 51 | 68 |
| Windows x64 (`x86_64-win64`) | 39 | 68 |
| Windows arm64 (`aarch64-win64`) | - | 68 |

Counts include the host itself. Every host ships the GNU binutils its targets need, built from source (binutils 2.42; the source is in each release), and for 3.3.1 wasm-ld. On Apple Silicon, 3.2.4's x86 targets run the x86_64 macOS compilers under Rosetta 2; the installer and the action set that up when you ask for one.

[versions/3.2.4/MATRIX.md](versions/3.2.4/MATRIX.md) and [versions/3.3.1/MATRIX.md](versions/3.3.1/MATRIX.md) list each target per host, and why the others aren't shipped.

## Builds and tags

`fpc -iW` prints the build, for example `3.2.4-rc2+1`. Its release tag uses `-b` instead of `+`: `3.2.4-rc2-b1`. `fpc -iV` stays `3.2.4`, so unit paths and `$fpcversion` behave as usual. A tag builds and releases only its own version. When 3.2.4 final ships, its builds restart at `3.2.4-b1`.

FPC 3.3.1+18 changes the [compiled unit format](versions/3.3.1/patches/README.md#custom-attributes), and 3.3.1+21
[changes it again](versions/3.3.1/patches/README.md#calls-on-aarch64-and-processor-names). 3.3.1+23 and the builds after
3.2.4-rc2+4 have [another format, too](versions/3.3.1/patches/README.md#records-with-variants-from-another-unit).
3.3.1+28 [changes it once more](versions/3.3.1/patches/README.md#named-currency-constants).
Rebuild your project and dependencies in a clean unit output directory when switching formats.

Every published release tag has passed the action test on every runner, so pin `uses:` to a release tag's full commit SHA rather than a moving branch.

## Licences

The scripts and docs here are yours under the Unlicense ([LICENSE](LICENSE)) or MIT ([LICENSE-MIT](LICENSE-MIT)), whichever you prefer. FPC keeps its own licences: the compiler is GPL 2.0 or later, the RTL and packages are LGPL with a static-linking exception (`rtl/COPYING.FPC`). GNU binutils is GPL 3.0 or later. wasm-ld and the wasm32-wasip1 sysroot keep wasi-sdk's licences ([licenses/wasi-sdk](licenses/wasi-sdk)), which ship next to them. Each release ships the complete source, and each patch in `versions/*/patches/` keeps the licence of the file it changes.

## Reference

Action inputs:

| input | default | |
|---|---|---|
| `version` | the identity in `toolchain.lock` | `3.2.4` or `3.3.1` (newest build), a tag (`3.2.4-rc2-b1`) or a build (`3.2.4-rc2+1`) |
| `targets` | none | cross targets, comma separated |
| `fpc` | `true` | also put this build's plain `fpc`, `instantfpc`, `fpcres` first on PATH |
| `cache` | `true` | cache the toolchain and sysroots |
| `sysroots` | none | Linux targets that need a libc sysroot, for example `aarch64-linux` |
| `sysroot-packages` | none | extra Ubuntu packages for the sysroots, for example `libicu74` |
| `repository` | `frostney/fpc-toolchain` | where the releases come from |
| `archives` | none | a directory of already downloaded release assets and their `SHA256SUMS` |

Outputs: `path` (the installed build), `root`, `version`, `identity`, `tag`, `cache-hit`, `sysroot-dir`, `sysroot-options`. Runners: `ubuntu-24.04`, `ubuntu-24.04-arm`, `macos-15`, `macos-15-intel`, `windows-latest`, `windows-11-arm` (3.3.1 only). Another host, or a target the host doesn't ship, stops the action with an error. The action checks the archives against `SHA256SUMS`, caches them with actions/cache in the runner tool cache, and uses a cached toolchain only if `fpc -iW` still matches.

Local installs: `--targets all` takes every target your host ships. Builds go to `~/.local/share/fpc-toolchains` (`%LOCALAPPDATA%\fpc-toolchains` on Windows); delete a build's directory to remove it. `toolchain.lock` ([example](toolchain.lock.example)) pins a build for a project: `sh install.sh --lock toolchain.lock` installs it, `fpc-toolchain check --lock toolchain.lock` fails on any other compiler.

Limits:

- FPC 3.2.4 builds no i386, i8086 or x86_64 cross compilers on Linux arm64: that host has no 80-bit `Extended`, and 3.2.4's soft-float fallback doesn't compile. FPC 3.2 has no Windows arm64.
- FPC 3.2.4 on Windows x64 has no x86_64 targets but Windows: its compiler has no 80-bit `Extended` and can't read their units. 3.3.1 reads them with soft x80.
- FPC 3.3.1's x86 compilers that run on arm64, and its x86_64 compiler that runs on 64-bit Windows, have no 80-bit `Extended`: they round `Extended` constants to `Double` at compile time. For i386 and x86_64 targets other than 64-bit Windows they do the same with `Currency` constants. Amounts above 225 billion can then lose their last digits: `900719925474.0993` becomes `900719925474.0992`, and near the largest amount up to 0.12 is missing or added.
- Targets that link against a vendor SDK (Apple, Android NDK, Solaris, Haiku, AROS, devkitARM, OpenBSD libc) ship compiler and units. You bring the SDK.
- aarch64-win64 and the Darwin targets assemble with clang. GitHub's runners have it; elsewhere install LLVM.

Linking libc (C libraries, `cthreads`) for another Linux needs that target's libc: `fpc-sysroot aarch64-linux <dir>` fetches it from Ubuntu packages and prints the FPC options.

### WebAssembly: native exceptions and C libraries

By default, FPC compiles `wasm32-wasip1` with branchful exceptions (`-CTbfexceptions`), which check a flag after calls. The `wasm32-wasip1` units archive also ships a full RTL (including `wasilibc`) and packages build compiled with native WebAssembly exceptions (`-CTwasmexceptions`, the standardized `exnref` / `try_table` proposal) in `units/wasm32-wasip1/exnref`. Pass `-CTwasmexceptions` to select them through the installed `fpc.cfg` (both via `fpc-3.3.1` and via `eval "$(fpc-toolchain env 3.3.1)"`):

```sh
fpc-3.3.1 -Pwasm32 -Twasip1 -CTwasmexceptions hello.pas && wasmtime run hello.wasm
```

Running `exnref` modules needs a runtime with standardized WebAssembly exception handling enabled: Wasmtime 47.0.0 or newer (enabled by default), or Node.js 24.15.0+ / 25.0.0+ (earlier Node.js 22–24.14 require `--experimental-wasm-exnref`).

FPC 3.3.1 links wasm32-wasip1 programs with its own linker, which cannot read the COMDAT groups, constructors and some relocations in objects that clang makes. With `-Xe`, it links them with wasm-ld instead, which every host archive ships in `cross/bin`, built by wasi-sdk 34. The wasm32-wasip1 units carry wasi-sdk's sysroot (wasi-libc, libc++, libc++abi, libunwind and compiler-rt's builtins), and the installed `fpc.cfg` puts it in the library path, with the C++ libraries built without exceptions (`noeh/`), wasi-sdk's default. That default also matches `-CTwasmexceptions` programs that link `-fno-exceptions` C++ libraries (such as ICU4C): `noeh/libc++.a` and `noeh/libc++abi.a` link cleanly without requiring `libunwind`. For C++ code compiled with `-fwasm-exceptions`, pass `-Fl<sysroot>/lib/wasm32-wasip1/eh` (and link `unwind`). Use the RTL unit `wasilibc` first in such a program: it links libc and the builtins, gives C's `malloc` the FPC heap (two allocators would overwrite each other), runs the C and C++ constructors and flushes C's stdio at exit. Link other C libraries, built for wasm32-wasip1 with wasi-sdk, with `{$linklib name}` and `-Fl`:

```pascal
program usec;
uses wasilibc;
function strlen(s: PChar): PtrUInt; cdecl; external name 'strlen';
begin
  writeln(strlen('hello'));
end.
```

```sh
fpc-3.3.1 -Pwasm32 -Twasip1 -CTwasmexceptions -Xe usec.pas && wasmtime run usec.wasm
```

Compiling C needs wasi-sdk itself (clang and headers), which the toolchain does not ship. On Linux, wasm-ld needs the system's `libstdc++` and `libtinfo.so.6`, and on Windows the Microsoft Visual C++ runtime, as wasi-sdk's own tools do; on Windows on Arm it is wasi-sdk's x64 build, which Windows 11 runs under emulation.

How it is built and why: [DESIGN.md](DESIGN.md).
