#!/usr/bin/env bash
# Build Audio Recorder for Linux (Wayland + Vulkan).
#
#   scripts/build.sh              Release into build/linux
#   scripts/build.sh --debug      Debug into build/linux_debug
#   scripts/build.sh --clean      remove build/ first
#   scripts/build.sh --packages   makepkg an Arch package into dist/linux
# Any other argument is passed to cmake.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

mode=Release
dir=build/linux
packages=0
clean=0
extra=()
for a in "$@"; do
    case "$a" in
        --debug)    mode=Debug; dir=build/linux_debug ;;
        --release)  mode=Release; dir=build/linux ;;
        --clean)    clean=1 ;;
        --packages) packages=1 ;;
        -h|--help)  sed -n '2,8p' "$0"; exit 0 ;;
        *)          extra+=("$a") ;;
    esac
done

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing tool: $1 ($2)" >&2; exit 1; }; }
need cmake "pacman -S cmake"
need ninja "pacman -S ninja"
need wayland-scanner "pacman -S wayland"
if ! command -v slangc >/dev/null 2>&1 && [[ -z "${SLANGC:-}" && -z "${VCE_SLANGC:-}" ]] &&
   [[ ! -x /opt/shader-slang/bin/slangc && ! -x /opt/shader-slang-bin/bin/slangc ]]; then
    echo "slangc not found: install shader-slang(-bin), or set SLANGC=/path/to/slangc" >&2
    exit 1
fi

if [[ ! -f src_AudioRecorder/src_AudioEngine/CMakeLists.txt ]]; then
    echo "submodules are empty; running: git submodule update --init --recursive"
    git submodule update --init --recursive
fi
# src_VkCanvasLbLaw and src_VulkanFontEngine are shared checkouts NEXT TO this app (one copy of each).
for d in src_VkCanvasLbLaw src_VulkanFontEngine; do
    [[ -d "../$d" ]] || { echo "missing ../$d: clone it next to this app" >&2; exit 1; }
done

((clean)) && rm -rf build dist

if ((packages)); then
    need makepkg "base-devel"
    mkdir -p dist/linux
    # The PKGBUILD (and the .desktop, icon, udev rule) live in the sibling repository test_AudioRecorder.
    (cd ../test_AudioRecorder/packaging/arch && AUDIO_RECORDER_LOCAL_SRC="$ROOT" PKGDEST="$ROOT/dist/linux" makepkg -f)
    ls -1 dist/linux
    exit 0
fi

slang=()
[[ -n "${SLANGC:-}" ]] && slang=(-DVCE_SLANGC="$SLANGC")
cmake -S . -B "$dir" -G Ninja -DCMAKE_BUILD_TYPE="$mode" "${slang[@]}" "${extra[@]}"
cmake --build "$dir"

echo "built $dir/audio_recorder"
