#!/bin/bash
set -euo pipefail

fail() { printf '%s\n' "$*" >&2; exit 1; }
valid_version() { [[ $1 =~ ^v[0-9]+\.[0-9]+\.[0-9]+-cuda\.[0-9]+$ ]]; }

root=${OLLAMA_CUDA_INSTALL_HOME:-"$HOME/Library/Application Support/GeekAudio/Ollama-CUDA"}
[[ $root == /* ]] || fail 'OLLAMA_CUDA_INSTALL_HOME must be an absolute path.'
[[ $(uname -s) == Darwin && $(uname -m) == x86_64 &&
    $(sysctl -in sysctl.proc_translated 2>/dev/null || true) != 1 ]] ||
    fail 'Ollama CUDA requires Intel x86-64 macOS.'

verify_files() (
    cd "$1"
    [[ -x ollama-cuda && -x ollama && -x lib/ollama/llama-server ]] ||
        fail 'The Ollama CUDA runtime is incomplete.'
    valid_version "$(cat VERSION)" || fail 'Invalid Ollama CUDA version.'
    /usr/bin/shasum -a 256 -c SHA256SUMS >/dev/null
    while IFS=$'\t' read -r path target; do
        [[ $(readlink "$path") == "$target" && -f $path ]] ||
            fail "Invalid package symlink: $path"
    done < SYMLINKS
    /usr/bin/codesign --verify --strict ollama
)

if [[ ${1:-} == --check && $# == 1 ]]; then
    verify_files "$root/current"
    printf 'Verified Ollama CUDA %s\n' "$(cat "$root/current/VERSION")"
    exit 0
fi
[[ $# == 0 ]] || fail "Usage: $0 [--check]"

source_dir=$(cd -- "$(dirname -- "$0")" && pwd -P)
verify_files "$source_dir"
version=$(cat "$source_dir/VERSION")
mkdir -p "$root"
lock="$root/.install-lock"
mkdir "$lock" || fail 'Another Ollama CUDA installation holds the lock.'
stage=''
trap 'if [[ -n $stage ]]; then rm -rf -- "$stage"; fi; rm -f -- "$lock/current"; rmdir -- "$lock"' EXIT

if [[ -e $root/current || -L $root/current ]]; then
    [[ -L $root/current ]] && valid_version "$(readlink "$root/current")" ||
        fail 'The current path is not a managed Ollama CUDA link.'
fi
destination="$root/$version"
if [[ -e $destination || -L $destination ]]; then
    [[ -d $destination && ! -L $destination ]] || fail 'Unexpected version path.'
    cmp -s "$source_dir/SHA256SUMS" "$destination/SHA256SUMS" ||
        fail 'A different package is already installed at this version.'
    verify_files "$destination"
else
    stage=$(mktemp -d "$root/.stage.XXXXXXXX")
    /usr/bin/ditto --norsrc "$source_dir" "$stage"
    verify_files "$stage"
    mv "$stage" "$destination"
    stage=''
fi
ln -s "$version" "$lock/current"
/bin/mv -fh "$lock/current" "$root/current"
printf 'Installed Ollama CUDA %s\nRun: "%s/current/ollama-cuda" serve\n' "$version" "$root"
