# agnos-builder

This is the builder repo for AGNOS, our Ubuntu based OS. This StarPilot build retains comma 3 support alongside the comma 3X and [comma four](https://comma.ai/shop/comma-four).

> [!NOTE]
> Use https://flash.comma.ai if you're looking to reflash your device to a clean factory state.

AGNOS includes all the software to boot and run a comma 3X and four.
This repo builds the two main parts of that (system and kernel) and packages it all up into a "release".

## Development

Any system that supports a recent [Docker](https://docs.docker.com/get-docker/) should work.

> [!NOTE]
> docker buildx version >0.15.0 is required

Run once to set things up:
```sh
git clone https://github.com/commaai/agnos-builder.git

cd agnos-builder
git submodule update --init agnos-kernel-sdm845
./tools/extract_tools.sh
```

### Building

1. (Optional) Because AGNOS currently packages dependencies that [openpilot](https://github.com/commaai/openpilot) uses, run `./sync_openpilot_dependencies.sh` to update them.

2. (Optional) The setup, reset, and updater UIs are Python [zipapps](https://docs.python.org/3/library/zipapp.html) built from openpilot using `tools/release/pack.py`. To rebuild them, run from the [openpilot](https://github.com/commaai/openpilot) repo:

    ```
    cd /path/to/openpilot
    python tools/release/pack.py -o /path/to/agnos-builder/userspace/root/usr/comma/setup openpilot.system.ui.setup
    python tools/release/pack.py -o /path/to/agnos-builder/userspace/root/usr/comma/reset openpilot.system.ui.reset
    python tools/release/pack.py -o /path/to/agnos-builder/userspace/root/usr/comma/updater openpilot.system.ui.updater
    ```

3. Build the kernel and system images:

    ```
    ./build_kernel.sh
    ./build_system.sh
    ```

    To build using [namespace.so](https://namespace.so) remote ARM64 builders, prefix with `NS=1`:

    ```
    NS=1 ./build_kernel.sh
    NS=1 ./build_system.sh
    ```

### Flashing

Flashing to a comma 3/3X (Be sure to set your device in QDL mode before flashing. Refer to [QDL MODE Section](https://flash.comma.ai/) for more information.):
```
./flash_kernel.sh
./flash_system.sh

./flash_all.sh 
```

In the event that flashing from building doesn't work, `scripts/download-from-manifest.py` allows you to download the latest AGNOS version for flashing.

> [!NOTE]
> If flashing on M-series Macs, you may need to run `brew install libusb` and then `sudo mkdir -p /usr/local/lib && sudo ln -s /opt/homebrew/lib/libusb-1.0.0.dylib /usr/local/lib/libusb.dylib` if getting "No backend available".

Validating changes:
* Running openpilot is a good smoketest for general AGNOS functionality
* [CI](https://github.com/commaai/agnos-builder/blob/master/.github/workflows/build.yaml) ensures the kernel and system builds work (and pushes the images for you to download)
* [this](https://github.com/commaai/agnos-builder/blob/master/TESTING.md) is the checklist we go through before shipping new AGNOS releases to openpilot

### macOS

Building the kernel on macOS requires `agnos-builder` to be in a [Case-sensitive](https://support.apple.com/lv-lv/guide/disk-utility/dsku19ed921c/mac) filesystem.

Use this to set it up:
```
diskutil apfs addVolume <disk> "Case-sensitive APFS" agnos
```
* replace `<disk>` with the `synthesized` disk in `diskutil list` that includes your main volume (e.g. Macintosh HD) - usually `disk3` on M-series Macs, `disk1` on Intel Macs
* `agnos` is the name of the new volume - can be replaced with an arbitrary name
* the volume is mounted automatically in `/Volumes/agnos`

## Contributing

Join us in the `#dev-agnos` channel on [Discord](https://discord.comma.ai).

A comma device is helpful for working on AGNOS, but there's still lots of interesting work to do without one.

* [Discord](https://discord.comma.ai)
* [openpilot Docs](https://docs.comma.ai)
* [Bounties](https://comma.ai/bounties)

### Roadmap

AGNOS's main priority is to provide a stable platform to [openpilot](https://github.com/commaai/openpilot).
The second priority is to be a good platform for all sorts of [robotics development](https://blog.comma.ai/a-drive-in-the-office/).

Now that AGNOS is good at running openpilot, the next things up are:
* speedups: build system, CI, boot time, etc.
* cleanups: Android kernel to mainline kernel, simplify the build system, etc.
* open source: AGNOS started with a bunch blobs for various things, like the bootloaders and weston. We want to move everything we can to open source versions built in this repo.

Some concrete things on the roadmap:
- [ ] <10s boot time https://github.com/commaai/agnos-builder/issues/110, https://github.com/commaai/openpilot/issues/30894
- [ ] make the image tiny, for fast updating and flashing https://github.com/commaai/agnos-builder/issues/225
- [x] update to Ubuntu 24.04 https://github.com/commaai/openpilot/issues/32386
- [ ] mainline Linux kernel https://github.com/commaai/openpilot/issues/32386
- [ ] fully open source
  - [ ] anything from `firmware/`: XBL, ABL, etc.
  - [ ] Weston https://github.com/commaai/agnos-builder/issues/16

## StarPilot image

Version 20.2.1 retains the C3 device tree, NVMe and Bluetooth configuration, the StarPilot installer and branding, C3 Python dependencies, and the validated WebRTC ICE fix. Both legacy CFFI and nanobind Raylib bindings are included. Run scripts/validate_starpilot_inputs.sh before building. Image publication and changing the openpilot download manifest are separate release steps.

## Optional Ground Control recovery

The standard build still uses an empty ramdisk. To include recovery, use an ARM64 Docker builder and a reviewed commit of [Flash](https://github.com/StarPilotHQ/flash) containing the native recovery tools. Set these inputs before running the normal kernel build.

```sh
export GROUND_CONTROL=1
export GC_FLASH_DIR=/path/to/flash
export GC_FLASH_REVISION="$(git -C "$GC_FLASH_DIR" rev-parse HEAD)"
export GC_PUBLIC_KEY=/path/to/release.pub.pem
export GC_RELEASE_BASE=https://releases.example.org/ground-control
./build_kernel.sh
```

Replace the example URL with the HTTPS directory used by the installer. Supply only the Ed25519 **public** release key. The build uses the existing AGNOS boot signing step. The packaging helper exports the pinned Flash tree, builds the ramdisk with this repository's slot tool, and verifies the final signature, kernel, load addresses, embedded tools and release configuration before replacing `output/boot.img`. A failed build must not be packaged. The usual system and OTA packaging commands then use that boot image.

For a packaging-only check with an existing unpatched kernel, run `scripts/ground_control.sh /path/to/Image-dtb output/test-boot.img` with the same variables and an existing output directory. Use a separate candidate for hardware qualification before updating either StarPilot manifest.

In Actions, set repository variables `GC_FLASH_REVISION` (full commit ID), `GC_PUBLIC_KEY_PEM` and `GC_RELEASE_BASE`. Select **Include Ground Control recovery** for a manual build with upload disabled. After qualification, setting `GROUND_CONTROL_ENABLED=1` selects the native build for subsequent workflow runs. Keep the Flash revision pinned until the replacement is reviewed. Updating a manifest to a boot image without recovery removes it on the next OTA.
