#!/usr/bin/env bash
# Builds Dawn, Google's WebGPU implementation, as one shared library for the machine this runs on, from Dawn's
# source at a pinned commit. The result is out/dawn/<target>/, holding the library and Dawn's license, where
# <target> names the system and processor, such as osx-arm64.
#
# It needs git, a C++20 compiler and Python 3. CMake and Ninja are installed into work/ at pinned versions, so
# a run here and a run in CI use the same ones.
# To adopt a new Dawn version: change `commit` and run this. It ends by loading the library it built.
set -euo pipefail
cd -P "$(dirname "$0")/.."

# The commit behind Dawn's release v20261124.184352, from https://github.com/google/dawn/releases.
commit=f90919280a8bf4abd0f89132d81bceb0792f7b45
cmake_version=4.4.5
ninja_version=1.13.2

case "$(uname -s)-$(uname -m)" in
  Darwin-arm64) target=osx-arm64 ;;
  Darwin-x86_64) target=osx-x64 ;;
  *) echo "dawn: no build for $(uname -s) $(uname -m) yet" >&2; exit 1 ;;
esac
library=libwebgpu_dawn.dylib
# The oldest macOS the library runs on. Dawn's release build sets the same value.
export MACOSX_DEPLOYMENT_TARGET=13.0

work=$PWD/work/dawn
rm -rf "$work" "out/dawn/$target"
mkdir -p "$work" "out/dawn/$target"

echo "dawn: install CMake $cmake_version and Ninja $ninja_version into work/"
python3 -m venv "$work/tools"
"$work/tools/bin/pip" install --quiet --disable-pip-version-check "cmake==$cmake_version" "ninja==$ninja_version"
PATH=$work/tools/bin:$PATH

echo "dawn: fetch Dawn at $commit"
git init --quiet "$work/source"
git -C "$work/source" fetch --quiet --depth 1 https://github.com/google/dawn.git "$commit"
git -C "$work/source" -c advice.detachedHead=false checkout --quiet FETCH_HEAD

echo "dawn: configure for $target"
# dawn-ci.cmake holds the settings of Dawn's own release build, including fetching Dawn's dependencies.
# The rest asks for one shared library instead of static ones and leaves out everything that isn't the library.
cmake -S "$work/source" -B "$work/build" -G Ninja -C "$work/source/.github/workflows/dawn-ci.cmake" \
  -DCMAKE_BUILD_TYPE=Release \
  -DDAWN_BUILD_MONOLITHIC_LIBRARY=SHARED \
  -DDAWN_BUILD_SAMPLES=OFF -DDAWN_BUILD_TESTS=OFF -DDAWN_USE_GLFW=OFF \
  -DTINT_BUILD_TESTS=OFF -DTINT_BUILD_CMD_TOOLS=OFF > "$work/configure.log"

echo "dawn: build"
cmake --build "$work/build" --target webgpu_dawn > "$work/build.log"

cp "$work/build/src/dawn/native/$library" "$work/source/LICENSE" "out/dawn/$target/"

echo "dawn: check that the library loads"
cc dawn/smoke.c -o "$work/smoke" -L "out/dawn/$target" -lwebgpu_dawn -Wl,-rpath,"$PWD/out/dawn/$target"
"$work/smoke"

echo "dawn: wrote out/dawn/$target/$library"
