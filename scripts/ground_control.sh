#!/usr/bin/env bash
# Build the recovery ramdisk before mkbootimg. Only the signing step mounts the boot key.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
kernel=${1:?Usage: ground_control.sh Image-dtb boot.img}
output=${2:?Missing boot output}
: "${GC_FLASH_DIR:?}" "${GC_FLASH_REVISION:?}" "${GC_RELEASE_BASE:?}" "${GC_PUBLIC_KEY:?}"
[[ $GC_FLASH_REVISION =~ ^[0-9a-f]{40}$ ]] || { echo "Pin a full Flash commit" >&2; exit 1; }
[[ -f "$kernel" && -f "$GC_PUBLIC_KEY" ]] || { echo "Missing kernel or public key" >&2; exit 1; }
# Export a reviewed revision without the working tree or Git metadata.
work=$(mktemp -d "$(dirname "$output")/gc-build.XXXXXXXX")
trap 'python3 -c "import shutil,sys; shutil.rmtree(sys.argv[1])" "$work"' EXIT
work=$(cd "$work" && pwd)
mkdir "$work/source" "$work/artifacts"
git -C "$GC_FLASH_DIR" archive "$GC_FLASH_REVISION" ground_control | tar -x -C "$work/source"
cp "$kernel" "$work/kernel"
openssl pkey -pubin -in "$GC_PUBLIC_KEY" -out "$work/public.pem"
image=$(docker build --quiet --platform linux/arm64 -f "$work/source/ground_control/recovery/Dockerfile" "$work/source")
run=(docker run --rm --platform linux/arm64 --network none --user "$(id -u):$(id -g)"
     -v "$work/artifacts:/out")
native() {
  "${run[@]}" -v "$work/source/ground_control:/workspace/ground_control:ro" \
    -v "$work/kernel:/kernel:ro" -v "$work/public.pem:/public.pem:ro" \
    -v "$root/userspace/root/usr/sbin/abctl:/abctl:ro" "$image" \
    python3 -B -m ground_control.recovery.native --kernel /kernel --public-key /public.pem \
    --release-base "$GC_RELEASE_BASE" "$@"
}

native prepare --abctl /abctl --build-epoch "${SOURCE_DATE_EPOCH:-$(date +%s)}" /out
"${run[@]}" -w /out -e PYTHON=python3 -v "$root/scripts/pack_boot.sh:/builder/scripts/pack_boot.sh:ro" \
  -v "$root/tools/mkbootimg:/builder/tools/mkbootimg:ro" -v "$root/vble-qti.key:/builder/vble-qti.key:ro" \
  "$image" bash /builder/scripts/pack_boot.sh ramdisk.cpio.gz 0x06000000
native verify /out/boot.img
mv "$work/artifacts/boot.img" "$output"
