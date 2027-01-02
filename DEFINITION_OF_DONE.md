# Definition of Done

Every applicable item below is a gate, not a suggestion.

## Implementation and checks

- The change matches the requested scope and keeps each supported version tree (`versions/3.2.4/`, `versions/3.3.1/`) reproducible from `scripts/fetch-source.sh`.
- Compiler, RTL, or patch-series fixes include a smoke check (`scripts/smoke-<name>.pas` enabled in `versions/<version>/toolchain.conf`) or regression test that exercises the fixed behavior.
- A fault that Free Pascal has already fixed is patched in, or comes with a newer base now. It is never left with only a
  note. A list of fixes that come with the newer base is no such note if moving the base is the next work after the
  build that has the list.
- `.github/workflows/ci.yml` passes on the final head: `lint` (`actionlint`, `shellcheck -S error scripts/*.sh scripts/fpc-toolchain`, PowerShell syntax check on `scripts/*.ps1`), `source` (`scripts/fetch-source.sh` for `3.2.4` and `3.3.1`), `activation` (`scripts/check-install-activation.sh` on Linux and macOS), and `download-retry`.
- Documentation (`README.md`, `DESIGN.md`) affected by the change is current, independent code review and specification checks are completed on the final head with all valid findings resolved, and the pull request description accurately reflects the final diff.

## Live verifier

The live verifier builds, installs, and exercises the toolchain or GitHub Action as a consumer would. It runs before handoff and, for a `merged` delivery, again on the merged revision on `main`.

### Before handoff

- **Compiler, patch-series, or build-script changes** (`versions/**`, `scripts/build-toolchain.sh`, `scripts/fetch-source.sh`, `scripts/bootstrap.sh`, `scripts/build-binutils.sh`, `scripts/wasi-sdk.sh`, `scripts/fpc-sysroot.sh`):
  1. Fetch the patched source tree (`scripts/fetch-source.sh <version> <src-dir>`) and build the affected toolchain with `scripts/build-toolchain.sh --version <version> --src <src-dir> --work <work-dir> --bootstrap <ppc> --build 0 ... native finish package`. When cross targets are affected, include `--targets <affected-targets> --unit-archives` and the `cross` step (`native cross finish package`) so the per-target unit archives are built and packaged alongside the host archive (or run a `workflow_dispatch` dry run of `.github/workflows/build.yml` on the branch).
  2. Install the built toolchain into a scratch root with `sh scripts/install.sh --root <scratch-root> --from <work-dir>/dist/<archive>.tar.xz`, adding `--targets <affected-targets>` when cross targets were built (or install the staged tree directly with `--from-dir <work-dir>/stage`).
  3. Run `scripts/smoke.sh --fpc <scratch-root>/bin/fpc-<version> --out <smoke-dir> --emulators` (optionally scoped with `--targets` to the built/affected targets), verify `scripts/check-smoke.sh` passes, and confirm `<smoke-dir>/smoke.tsv` contains the passing `<target>:<name>` row for the changed behavior.
- **Installer or GitHub Action changes** (`action.yml`, `scripts/action*.sh`, `scripts/install.sh`, `scripts/install.ps1`, `scripts/fpc-toolchain*`):
  - Confirm `ci.yml`'s `activation` and `download-retry` jobs pass, and run `.github/workflows/action-test.yml` (or exercise the changed installer/action path directly against a real release or dry-run artifact).
- **Helper paths not exercised by the standard workflows** (including `scripts/fpc-sysroot.sh` and `scripts/fpc-toolchain*`):
  - Exercise the helper from the reviewed revision directly against a scratch installation (never relying only on an older published release's bundled copy): for `scripts/fpc-sysroot.sh`, fetch a sysroot into scratch space and cross-link a libc-using program with the returned flags; for `scripts/fpc-toolchain` and `scripts/fpc-toolchain.ps1`, run the changed subcommand(s) directly against a scratch root.
- **Docs-only changes** that do not alter `versions/`, `scripts/`, `action.yml`, or `.github/workflows/`: confirm `ci.yml` passes and referenced paths and commands match the repository.

### After merge (`merged` delivery)

- Wait for `.github/workflows/ci.yml` to pass on the merge commit on `main`.
- **Compiler, patch-series, or build-script changes**: confirm the merged revision on `main` (re-running the build, install, and `scripts/smoke.sh` + `scripts/check-smoke.sh` check against the merge commit, or a `build.yml` `workflow_dispatch` dry run on `main`, especially when concurrent commits landed before the merge).
- **Installer, GitHub Action, or helper changes**: confirm `.github/workflows/action-test.yml` passes on `main` and repeat any direct helper or sysroot check above against the merged revision on `main`.
- **Docs-only changes**: confirm the updated files and passing `ci.yml` on `main`.
- **Release boundary**: Tagging a release (`*-b<N>`), running `.github/workflows/smoke.yml` on the published release across all hosts, and bumping downstream consumers' `toolchain.lock` or workflow pins belong to release publication rather than ordinary `merged` deliveries.
