#!/bin/bash
set -euo pipefail

fail() { printf '%s\n' "$*" >&2; exit 1; }
[[ $# == 5 ]] || fail "Usage: $0 <built Ollama binary> <Ollama native directory> <extracted Hackintosh-cuda v0.2.1 ZIP> <version> <output directory>"
[[ $(uname -s) == Darwin && $(uname -m) == x86_64 &&
    $(sysctl -in sysctl.proc_translated 2>/dev/null || true) != 1 ]] ||
    fail 'This CUDA profile requires an Intel x86-64 macOS host.'

ollama=$1
native=$(cd -- "$2" && pwd -P)
inference=$(cd -- "$3" && pwd -P)
version=$4
[[ $version =~ ^v[0-9]+\.[0-9]+\.[0-9]+-cuda\.[0-9]+$ ]] || fail 'Invalid Ollama CUDA version.'
repo=$(cd -- "$(dirname -- "$0")/.." && pwd -P)
output_parent=$(cd -- "$(dirname -- "$5")" && pwd -P)
output="$output_parent/$(basename -- "$5")"
[[ -x $ollama && -x $native/llama-server && -x $native/llama-quantize && -f $native/libggml-base.1.dylib ]] ||
    fail 'The Ollama binary and matching native runtime are required.'
[[ ! -e $output && ! -L $output ]] || fail "Output directory already exists: $output"
for binary in "$ollama" "$native/llama-server"; do
    /usr/bin/lipo "$binary" -verify_arch x86_64
done

(
    cd "$inference"
    grep -qxF 'version=v0.2.1' VERSION
    grep -qxF 'layout=multi-sm-v1' VERSION
    /usr/bin/shasum -a 256 -c SHA256SUMS >/dev/null
)
profile="$inference/targets/sm_86"
[[ -x $profile/bin/vector_add && -f $profile/bin/libggml-cuda.dylib &&
    -f $profile/renderer/libvulkan_nouveau.dylib ]] ||
    fail 'The inference package does not contain the RTX 3080 profile.'

stage=$(mktemp -d "$output_parent/.ollama-cuda.XXXXXXXX")
trap 'rm -rf -- "$stage"' EXIT
libs="$stage/lib/ollama"
mkdir -p "$libs/cuda_nvk" "$stage/licenses"
cp -p "$ollama" "$stage/ollama"
/usr/bin/codesign --force --sign - "$stage/ollama"
cp -p "$repo/scripts/install-darwin-cuda.sh" "$stage/install.sh"
cp -p "$repo/docs/darwin-cuda.md" "$stage/README.md"
cp -p "$repo/LICENSE" "$stage/licenses/Ollama-LICENSE"
printf '%s\n' "$version" > "$stage/VERSION"
cp -pP "$native/"{llama-server,llama-quantize} "$native/"lib{ggml,llama,mtmd}* "$libs/"
cp -pP "$profile/bin/"lib*.dylib "$profile/bin/vector_add" "$libs/cuda_nvk/"
ln -s libggml-cuda.dylib "$libs/cuda_nvk/libggml-cuda.so"
cp -RPp "$profile/cuda" "$profile/renderer" "$libs/"
cp -p "$profile/VERSION" "$stage/HACKINTOSH-CUDA-VERSION"
cp -p "$inference/"{LICENSE,NOTICE,LICENSE.llama.cpp} "$stage/licenses/"
for license in "$native/"*LICENSE*; do
    [[ -f $license ]] || continue
    cp -p "$license" "$stage/licenses/Ollama-$(basename -- "$license")"
done

cat > "$stage/ollama-cuda" <<'LAUNCHER'
#!/bin/bash
set -euo pipefail

root=$(cd -- "$(dirname -- "$0")" && pwd -P)
runtime="$root/lib/ollama"
unset DYLD_LIBRARY_PATH DYLD_FALLBACK_LIBRARY_PATH DYLD_INSERT_LIBRARIES GGML_BACKEND_PATH
export CUDA_VK_ICD_LIBRARY="${CUDA_VK_ICD_LIBRARY:-$runtime/renderer/libvulkan_nouveau.dylib}"
export NVK_CUDA_VA_GUARD_RANGE="${NVK_CUDA_VA_GUARD_RANGE:-0x200000000:0x1000000000}"
export OLLAMA_HOST="${OLLAMA_HOST:-127.0.0.1:11435}"
export GGML_CUDA_PDL=0 OLLAMA_LLM_LIBRARY=cuda_nvk

if [[ ${1:-} == serve ]]; then
    if [[ $CUDA_VK_ICD_LIBRARY != /* || ! -f $CUDA_VK_ICD_LIBRARY ]]; then
        printf 'CUDA_VK_ICD_LIBRARY must name an existing NVK dylib by absolute path.\n' >&2
        exit 1
    fi
    target=$("$runtime/cuda_nvk/vector_add" --probe-target)
    if ! grep -qxF 'CUDA target: sm_86' <<< "$target"; then
        printf 'The bundled CUDA backend requires a working RTX 3080 sm_86 profile.\n%s\n' "$target" >&2
        exit 1
    fi
fi
exec "$root/ollama" "$@"
LAUNCHER
chmod 755 "$stage/ollama-cuda"
(
    cd "$stage"
    LC_ALL=C find . -type l -print | LC_ALL=C sort | while IFS= read -r path; do
        printf '%s\t%s\n' "$path" "$(readlink "$path")"
    done > SYMLINKS
    LC_ALL=C find . -type f ! -name SHA256SUMS -print | LC_ALL=C sort | while IFS= read -r path; do
        /usr/bin/shasum -a 256 "$path"
    done > SHA256SUMS
    /usr/bin/shasum -a 256 -c SHA256SUMS >/dev/null
)
mv "$stage" "$output"
trap - EXIT
printf 'Staged Ollama CUDA launcher at %s/ollama-cuda\n' "$output"
