#!/usr/bin/env bash
set -e

DEFCONFIG=tici_defconfig
GROUND_CONTROL=${GROUND_CONTROL:-0}
case "$GROUND_CONTROL" in
  0) ;;
  1) : "${GC_FLASH_DIR:?}" "${GC_FLASH_REVISION:?}" "${GC_RELEASE_BASE:?}" "${GC_PUBLIC_KEY:?}" ;;
  *) echo "GROUND_CONTROL must be 0 or 1" >&2; exit 1 ;;
esac

# Get directories and make sure we're in the correct spot to start the build
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" >/dev/null && pwd)"
TOOLS=$DIR/tools
TMP_DIR=/tmp/agnos-builder-tmp
OUTPUT_DIR=$DIR/output
BOOT_IMG=./boot.img
cd $DIR

if [[ "$(uname)" == 'Darwin' ]]; then
  BASE_VOLUME_PATH=$(echo $DIR | grep -o "^/Volumes/[^/]*" || echo "/")
  if ! diskutil info -plist $BASE_VOLUME_PATH | grep -q "<string>Case-sensitive APFS</string>"; then
    echo "---------------   macOS support   ---------------"
    echo "Ensure you are in a Case-sensitive APFS volume to build the AGNOS kernel."
    echo "https://github.com/commaai/agnos-builder?tab=readme-ov-file#macos"
    echo "-------------------------------------------------"
    exit 1
  fi
fi

# Setup kernel build container
echo "Building agnos-meta-builder docker image"
export DOCKER_BUILDKIT=1
docker build -f Dockerfile.builder -t agnos-meta-builder $DIR \
  --build-arg UNAME=$(id -nu) \
  --build-arg UID=$(id -u) \
  --build-arg GID=$(id -g)
echo "Starting agnos-meta-builder container"
CONTAINER_ID=$(docker run -d -v $DIR:$DIR -w $DIR agnos-meta-builder)

# Cleanup container on exit
trap "echo \"Cleaning up container:\"; \
docker container rm -f $CONTAINER_ID" EXIT

# Clone kernel if not done already
if git submodule status --cached agnos-kernel-sdm845/ | grep "^-"; then
  echo "Cloning agnos-kernel-sdm845"
  git submodule update --init agnos-kernel-sdm845
fi

$DIR/tools/extract_tools.sh

build_kernel() {
  cd agnos-kernel-sdm845

  # Build parameters
  ARCH=$(uname -m)
  if [ "$ARCH" != "arm64" ] && [ "$ARCH" != "aarch64" ]; then
    export CROSS_COMPILE=$TOOLS/aarch64-linux-gnu-gcc/bin/aarch64-linux-gnu-
    export CC=$TOOLS/aarch64-linux-gnu-gcc/bin/aarch64-linux-gnu-gcc
    export LD=$TOOLS/aarch64-linux-gnu-gcc/bin/aarch64-linux-gnu-ld.bfd
  fi

  # Build arm64 arch
  export ARCH=arm64

  # Set ccache dir
  export CCACHE_DIR=$DIR/.ccache

  # Force ccache usage for kernel build (both target and host compilers)
  export PATH="/usr/lib/ccache:$PATH"
  export HOSTCC="ccache gcc"
  export HOSTCXX="ccache g++"

  # Keep the kernel banner independent of the host account and container hostname.
  # Kernel version, compiler, build timestamp and source provenance stay intact.
  export KBUILD_BUILD_USER="docker"
  export KBUILD_BUILD_HOST="starpilot"

  # Disable all warnings
  export KCFLAGS="-w"

  # Load defconfig and build kernel
  echo "-- First make --"
  make $DEFCONFIG O=out
  echo "-- Second make: $(nproc --all) cores --"
  make -j$(nproc --all) O=out  # Image-dtb

  # Turn on if you want perf
  # LDFLAGS=-static make -j$(nproc --all) -C tools/perf

  # Copy over Image-dtb
  mkdir -p $TMP_DIR
  cd $TMP_DIR
  cp $DIR/agnos-kernel-sdm845/out/arch/arm64/boot/Image-dtb .

  mkdir -p "$OUTPUT_DIR"
  if [[ "$GROUND_CONTROL" == 1 ]]; then
    mv Image-dtb "$OUTPUT_DIR/Image-dtb"
  else
    bash "$DIR/scripts/pack_boot.sh"
    mv "$BOOT_IMG" "$OUTPUT_DIR/"
  fi
  cd $DIR/agnos-kernel-sdm845

  echo "-- Install kernel UAPI headers --"
  rm -rf $OUTPUT_DIR/linux-headers
  make headers_install O=out INSTALL_HDR_PATH=$OUTPUT_DIR/linux-headers
}

# Run build_kernel in container
docker exec -e GROUND_CONTROL="$GROUND_CONTROL" -u $(id -nu) $CONTAINER_ID bash -c "set -e; export DEFCONFIG=$DEFCONFIG DIR=$DIR TOOLS=$TOOLS TMP_DIR=$TMP_DIR OUTPUT_DIR=$OUTPUT_DIR BOOT_IMG=$BOOT_IMG; $(declare -f build_kernel); build_kernel"

if [[ "$GROUND_CONTROL" == 1 ]]; then
  "$DIR/scripts/ground_control.sh" "$OUTPUT_DIR/Image-dtb" "$OUTPUT_DIR/boot.img"
fi
