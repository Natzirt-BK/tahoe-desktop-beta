#!/usr/bin/env bash
# Compare unmodified upstream archives with an optional pair of local source trees.
set -euo pipefail
if (( $# != 2 && $# != 4 )); then
    echo "Usage: $0 dolphin.tar.gz kio.tar.gz [dolphin-source kio-source]" >&2
    exit 2
fi
here=$(cd "$(dirname "$0")" && pwd)
temp=$(mktemp -d)
trap 'rm -rf -- "$temp"' EXIT
check_patch() {
    local name=$1 archive=$2 patch=$3 expected=$4
    local work="$temp/$name"
    mkdir -p "$work"
    tar -xzf "$archive" --strip-components=1 -C "$work"
    test -d "$work/src"
    cp -a "$work/src" "$temp/$name-base"
    git -C "$work" init -q
    git -C "$work" apply --check "$here/$patch"
    git -C "$work" apply "$here/$patch"
    if [[ -n "$expected" ]]; then
        diff -qr "$work/src" "$expected/src"
    fi
    git -C "$work" apply --reverse "$here/$patch"
    diff -qr "$temp/$name-base" "$work/src"
    echo "$name passed"
}
finder=tahoe.patch
if [[ ! -f "$here/$finder" ]]; then finder=finder-26.12.0.patch; fi
check_patch dolphin "$1" "$finder" "${3:-}"
check_patch kio "$2" kio-6.33.0.patch "${4:-}"
