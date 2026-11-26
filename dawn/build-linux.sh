#!/usr/bin/env bash
# Runs dawn/build.sh for Linux in a pinned container, so the library doesn't depend on the machine that built
# it and needs only glibc 2.28, the version in that container. It builds for the processor of the machine it
# runs on, and needs only Docker.
set -euo pipefail
cd -P "$(dirname "$0")/.."

# PyPA's manylinux_2_28 images. Dawn's own Linux release build uses the same glibc 2.28 baseline.
case "$(docker version --format '{{.Server.Arch}}')" in
  amd64) image=quay.io/pypa/manylinux_2_28_x86_64@sha256:55a36963bc0504cdf004011001c1072306402f0b8b83be5a5eba7068f93eec53 ;;
  arm64) image=quay.io/pypa/manylinux_2_28_aarch64@sha256:126d9eea9d6b1717f3e17b2b3ac51da04ef159a5f935dac36fe92d621dc8f246 ;;
  *) echo "dawn: no Linux build for this processor yet" >&2; exit 1 ;;
esac

mkdir -p out
# Only the scripts and out/ are shared with the container. The source and build trees stay inside it and go
# away with it.
docker run --rm -i -v "$PWD/dawn":/repo/dawn:ro -v "$PWD/out":/repo/out -w /repo -e owner="$(id -u):$(id -g)" \
  "$image" bash -euo pipefail -s <<'EOF_CONTAINER'
# The packages Dawn's Linux release build installs.
dnf install -y -q mesa-libGL-devel libxcb libxcb-devel libX11-xcb libXcursor-devel libXrandr-devel \
  libXinerama-devel libXi-devel libXext-devel libxkbcommon libxkbcommon-devel libxkbcommon-x11-devel \
  mesa-vulkan-drivers wayland-protocols-devel wayland-devel > /dev/null

# One compiler job per 2 GB of memory, and no more than one per processor. With a job per processor, a machine
# with many processors and little memory runs out of memory and the build is killed.
jobs=$(awk '/MemTotal/ { print int($2 / 1048576 / 2) }' /proc/meminfo)
if [ "$jobs" -lt 1 ]; then jobs=1; fi
if [ "$jobs" -gt "$(nproc)" ]; then jobs=$(nproc); fi
export CMAKE_BUILD_PARALLEL_LEVEL=$jobs

dawn/build.sh
# The container runs as root; hand the result to whoever ran this script.
chown -R "$owner" out
EOF_CONTAINER
