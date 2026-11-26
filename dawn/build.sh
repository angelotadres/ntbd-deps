#!/usr/bin/env bash
# Builds Dawn, Google's WebGPU implementation, as one shared library for the machine this runs on, from Dawn's
# source at a pinned commit. The result is out/dawn/<target>/, where <target> names the system and processor,
# such as osx-arm64. It holds the library, Dawn's license and the licenses of the projects compiled into the
# library. On Windows it also holds the shader compiler Dawn loads. On macOS and Linux the library is stripped
# of its symbol table, and out/dawn/<target>-unstripped/ holds it as built, for reading a crash inside Dawn.
# out/dawn/api/ holds dawn.json, the description of the library's API that Dawn generates its own header from.
#
# It needs git, a C++20 compiler and Python 3. CMake and Ninja are installed into work/ at pinned versions, so
# a run here and a run in CI use the same ones. For Linux, run dawn/build-linux.sh, which runs this script in a
# pinned container. On Windows, run it in Git Bash, with Visual Studio's C++ tools installed.
# To adopt a new Dawn version: change `chrome` and `commit` and run this. It ends by loading the library it built.
set -euo pipefail
cd -P "$(dirname "$0")/.."

# The Dawn commit that this version of Chrome is built with. Chromium's DEPS file names it as dawn_revision:
# https://chromium.googlesource.com/chromium/src/+/refs/tags/<chrome>/DEPS
chrome=159.0.8154.34
commit=69bfa246b5d7369f73c807d37648e25370f4db40
cmake_version=4.4.5
ninja_version=1.13.2

# What differs by system: the name of Python, where a Python environment keeps its programs, what CMake
# generates, what it builds, where the build leaves the files that go into the output folder, and the command
# that strips a library of the symbols it doesn't need to be loaded. A Windows DLL has none to strip.
python=python3 programs=bin generate=(-G Ninja) targets=(webgpu_dawn) built=src/dawn/native strip=()
case "$(uname -s)-$(uname -m)" in
  Darwin-arm64) target=osx-arm64 files=(libwebgpu_dawn.dylib) strip=(strip -x) ;;
  Darwin-x86_64) target=osx-x64 files=(libwebgpu_dawn.dylib) strip=(strip -x) ;;
  Linux-x86_64) target=linux-x64 files=(libwebgpu_dawn.so) strip=(strip --strip-unneeded) ;;
  Linux-aarch64) target=linux-arm64 files=(libwebgpu_dawn.so) strip=(strip --strip-unneeded) ;;
  MINGW*|MSYS*)
    # The build is for the processor type of the Python that runs it, whatever the machine's own is: CMake is
    # installed by that Python, and the check at the end loads the library into it.
    python=python programs=Scripts built=Release
    case "$(python -c 'import sysconfig; print(sysconfig.get_platform())')" in
      win-amd64*) target=win-x64 generate=(-A x64) ;;
      win-arm64*) target=win-arm64 generate=(-A ARM64) ;;
      *) echo "dawn: no build for this Python's processor type yet" >&2; exit 1 ;;
    esac
    # CMake generates Visual Studio projects, because Visual Studio finds its own compiler and Ninja would need
    # it set up first. Visual Studio builds one project at a time unless told otherwise.
    export CMAKE_BUILD_PARALLEL_LEVEL=${CMAKE_BUILD_PARALLEL_LEVEL:-$NUMBER_OF_PROCESSORS}
    # Dawn's release settings use Microsoft's shader compiler, which Dawn loads from beside its own library.
    targets=(webgpu_dawn dxcompiler) files=(webgpu_dawn.dll dxcompiler.dll) ;;
  *) echo "dawn: no build for $(uname -s) $(uname -m) yet" >&2; exit 1 ;;
esac
# The oldest macOS the library runs on; it has no effect elsewhere. Dawn's release build sets the same value.
export MACOSX_DEPLOYMENT_TARGET=13.0

work=$PWD/work/dawn
# Runs a command with its output in a log file, and shows the log only if the command fails: from the first
# error when it names one, because compilers print pages of notes after it.
logged() {
  local log=$1 first
  shift
  "$@" > "$log" 2>&1 && return
  if first=$(grep -n -m 1 -E 'FAILED:|error:|: (fatal )?error [A-Z]+[0-9]+' "$log"); then
    tail -n "+${first%%:*}" "$log" | head -n 120 >&2
  else
    tail -n 60 "$log" >&2
  fi
  exit 1
}
rm -rf "$work" "out/dawn/$target" "out/dawn/$target-unstripped" out/dawn/api
mkdir -p "$work" "out/dawn/$target" out/dawn/api

echo "dawn: install CMake $cmake_version and Ninja $ninja_version into work/"
"$python" -m venv "$work/tools"
PATH=$work/tools/$programs:$PATH
python -m pip install --quiet --disable-pip-version-check "cmake==$cmake_version" "ninja==$ninja_version"

echo "dawn: fetch Dawn at $commit, the one in Chrome $chrome"
git init --quiet "$work/source"
# Chrome's commits are on release branches, which Dawn's GitHub mirror doesn't have.
git -C "$work/source" fetch --quiet --depth 1 https://dawn.googlesource.com/dawn "$commit"
# The two line-ending settings keep git on Windows from rewriting line endings, which Dawn's .gitattributes
# asks for there. The source and the license are then the same bytes on every system.
git -C "$work/source" -c advice.detachedHead=false -c core.autocrlf=false -c core.eol=lf \
  checkout --quiet FETCH_HEAD

echo "dawn: configure for $target"
# Asks CMake to describe the build it sets up, which dawn/notices.py reads.
mkdir -p "$work/build/.cmake/api/v1/query"
touch "$work/build/.cmake/api/v1/query/codemodel-v2"
# dawn-ci.cmake holds the settings of Dawn's own release build, including fetching Dawn's dependencies.
# The rest asks for one shared library instead of static ones and leaves out everything that isn't the library.
# The last line has an effect only on Windows: it links Microsoft's C++ runtime into the DLLs, which otherwise
# need it installed on the machine that loads them. Abseil, one of Dawn's dependencies, has its own setting.
logged "$work/configure.log" \
  cmake -S "$work/source" -B "$work/build" "${generate[@]}" -C "$work/source/.github/workflows/dawn-ci.cmake" \
  -DCMAKE_BUILD_TYPE=Release \
  -DDAWN_BUILD_MONOLITHIC_LIBRARY=SHARED \
  -DDAWN_BUILD_SAMPLES=OFF -DDAWN_BUILD_TESTS=OFF -DDAWN_USE_GLFW=OFF \
  -DTINT_BUILD_TESTS=OFF -DTINT_BUILD_CMD_TOOLS=OFF \
  -DCMAKE_MSVC_RUNTIME_LIBRARY=MultiThreaded -DABSL_MSVC_STATIC_RUNTIME=ON

echo "dawn: build"
logged "$work/build.log" cmake --build "$work/build" --config Release --target "${targets[@]}"

for file in "${files[@]}"; do cp "$work/build/$built/$file" "out/dawn/$target/"; done
cp "$work/source/LICENSE" "out/dawn/$target/"
cp "$work/source/src/dawn/dawn.json" out/dawn/api/
python dawn/notices.py "$work/source" "$work/build" "out/dawn/$target/THIRD-PARTY-NOTICES.txt" "${targets[@]}"
if [ "${#strip[@]}" -gt 0 ]; then
  mkdir "out/dawn/$target-unstripped"
  cp "out/dawn/$target/${files[0]}" "out/dawn/$target-unstripped/"
  "${strip[@]}" "out/dawn/$target/${files[0]}"
fi

echo "dawn: check that the library loads"
python dawn/smoke.py "out/dawn/$target/${files[0]}"

echo "dawn: wrote out/dawn/$target/"
