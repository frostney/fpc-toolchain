#!/usr/bin/env bash
# action-test-layout.sh assets|seed|saved|check — the action test's cache layout job (#33), on a Windows runner whose
# workspace is on another drive than the tool cache (windows-latest: D:\a\..., C:\hostedtoolcache).
# actions/cache stores the install directory relative to the workspace. A runner whose workspace is on the tool
# cache's drive (windows-11-arm before its workspace moved to D:) saves it as ../../../hostedtoolcache/..., and a
# runner with its workspace on D: restores that entry to D:\hostedtoolcache\..., where install does not look.
#   assets         the build's assets for this host in $RUNNER_TEMP/dist (a dry run's artifact has them already),
#                  downloaded from the release otherwise; write tag= to $GITHUB_OUTPUT
#   seed           as a runner with its workspace on the tool cache's drive: resolve the action's key and
#                  directory, make the directory a small complete-looking entry (its .complete marker; a whole
#                  toolchain would only fill the cache), write workspace=, key= and dir= to $GITHUB_OUTPUT
#   saved KEY DIR  the seeded entry exists; remove DIR, so only actions/cache can bring the entry back
#   check DIR HIT  after the action ran on this runner: nothing was restored onto the workspace's drive, and the
#                  action reports a cache hit only if it used the restored toolchain (here it cannot)
# assets and seed read INPUT_VERSION, INPUT_TARGETS, INPUT_REPOSITORY and INPUT_ARCHIVES, as action.yml passes them.
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
ws=${GITHUB_WORKSPACE:?} tc=${RUNNER_TOOL_CACHE:?}
drive() { case $1 in [A-Za-z]:*) printf '%s' "${1:0:1}" | tr '[:lower:]' '[:upper:]' ;; *) echo "not a Windows path: $1" >&2; exit 1 ;; esac; }
# DIR as the relative entry restores it on this runner: the same path on the workspace's drive
stray() { cygpath -u "$(drive "$ws")${1:1}"; }

case ${1:-} in
  assets)
    o=$(mktemp)
    GITHUB_OUTPUT=$o bash "$here/scripts/action.sh" resolve
    tag=$(sed -n 's/^tag=//p' "$o"); host=$(sed -n 's/^host=//p' "$o"); rm -f "$o"
    d=$RUNNER_TEMP/dist
    if ! ls "$d"/SHA256SUMS* >/dev/null 2>&1; then
      pats=(-p "fpc-$tag-$host.zip" -p SHA256SUMS)
      [ -z "${INPUT_TARGETS:-}" ] || pats+=(-p "fpc-$tag-units-$INPUT_TARGETS.zip")
      gh release download "$tag" -R "$GITHUB_REPOSITORY" -D "$d" "${pats[@]}"
    fi
    echo "assets of $tag for $host in $d: $(cd "$d" && echo *)"
    echo "tag=$tag" >> "$GITHUB_OUTPUT" ;;
  seed)
    [ "$(drive "$ws")" != "$(drive "$tc")" ] ||
      { echo "::error::workspace $ws is on the tool cache's drive ($tc): this job needs a runner where they differ"; exit 1; }
    other="$(drive "$tc")${ws:1}"
    mkdir -p "$(cygpath -u "$other")"
    o=$(mktemp)
    GITHUB_WORKSPACE=$other GITHUB_OUTPUT=$o bash "$here/scripts/action.sh" resolve
    key=$(sed -n 's/^key=//p' "$o"); dir=$(sed -n 's/^dir=//p' "$o"); rm -f "$o"
    mkdir -p "$(cygpath -u "$dir")"; echo "seed entry of $GITHUB_REPOSITORY run $GITHUB_RUN_ID" > "$(cygpath -u "$dir")/.complete"
    echo "seed as workspace $other: key $key, directory $dir"
    { echo "workspace=$other"; echo "key=$key"; echo "dir=$dir"; } >> "$GITHUB_OUTPUT" ;;
  saved)
    key=${2:?} dir=${3:?}
    got=$(gh cache list -R "$GITHUB_REPOSITORY" --key "$key" --json key --jq ".[] | select(.key == \"$key\") | .key")
    [ "$got" = "$key" ] || { echo "::error::no cache entry $key: the seed was not saved"; exit 1; }
    rm -rf "$(cygpath -u "$dir")" "$(stray "$dir")"
    echo "seeded $key; removed $dir" ;;
  check)
    dir=${2:?} hit=${3:?} bad=0
    if [ -e "$(stray "$dir")" ]; then
      echo "::error::actions/cache restored the toolchain to $(cygpath -w "$(stray "$dir")"), not $dir"; bad=1
    fi
    if [ "$hit" = true ]; then
      echo "::error::cache-hit is true, but no entry for this workspace was saved: install did not use a restored toolchain"; bad=1
    fi
    [ $bad = 0 ] && echo "entry saved from another workspace: no hit, nothing restored outside $dir"
    exit $bad ;;
  *) echo "usage: action-test-layout.sh assets|seed|saved KEY DIR|check DIR HIT" >&2; exit 2 ;;
esac
