# StarPilot AGNOS 21.0.2

- Restore Wi-Fi on boards without a SOM-specific file using the modem partition’s default board data.

# StarPilot AGNOS 21.0.1

- **agnos-builder** is based on comma's `b96a418`, Disable SELinux (#820).
- **agnos-kernel-sdm845** is based on comma's `32f54e7`, Disable SELinux (#175).
- **openpilot** is based on StarPilot's `testing` plus comma's `9a6f7ad`, AGNOS 21 (#39739), without its `agnos.json`.

---

# What Changed

## Comma three support

- The kernel keeps PCIe, NVMe and `comma_tici.dts`.
- The amplifier config, GPIOs, NVMe mount and power monitor are kept (#816).
- `comma.sh` gives `/data/media` to the comma user, because root mounts the NVMe drive.

## Bluetooth

- The kernel has the Bluetooth, HIDRAW and crypto options and the Bluetooth UART on.
- The kernel has fixes for the UART driver, LE and BNEP. An iPhone's hotspot needs BNEP.
- D-Bus, BlueZ, bluealsa and rfkill are back, and avahi runs on D-Bus.
- `services.sh` runs these services. openpilot can replace one from `/run/service-overrides`, because StarPilot has its own bluealsa and avahi settings.
- `trim.sh` stops D-Bus from starting a second wpa_supplicant or avahi.

## V-ASM and speed limit signs

- `boot.sh` starts the CDSP and mounts `/dsp` again (removed in #814).
- `libcutils.so.0` and `liblog.so.0` are back (removed in #784), because the DSP libraries load them.

## StarPort and Galaxy

- `networkd.py` adds holds, the car's Wi-Fi, saved network settings, Bluetooth hotspots and the phone tunnel's DNS.
- The hotspot's firewall rules moved from `rules.v4` to `networkd.py`. Comma's fixed rules (#805) block clients of the Galaxy hotspot.
- The kernel allows `SO_BINDTODEVICE` without root, for Galaxy.
- The kernel has SDE writeback, for StarPort's video.
- WebRTC has an ICE fix.

Merging comma's `networkd.py` drops `HOTSPOT_RULES` and `stop_hotspot()` without a conflict.

## Wi-Fi and cellular

- `11k_offload_enable_bitmask=0` is set, because a second station crashes the Wi-Fi firmware.
- The PPP queue is longer, for cellular.

## Screen

- AGNOS 21 has no GPU libraries, so the UI draws on the CPU.
- raylib is comma's post122 with `renderer.patch`, which makes CPU drawing faster.
- The kernel has an OLED fix for the comma four.

## Setup, reset and updater

- All three are zipapps of comma's openpilot at `9a6f7ad`, not the Nuitka apps (#752).
- `patch_setup.py` makes setup ask as "AGNOSSetup-21".
- `pack_apps.py` builds them, and `validate_starpilot_inputs.sh` checks their hashes.
- The updater from older releases hands over to ours.
- `comma.sh` waits for setup to end, because the installer needs the screen.
- The installer and background are StarPilot's.

## Other StarPilot needs

- `/etc/timezone` and `/etc/localtime` point to `/data` (removed in #804), because `timed.py` sets the time zone there.
- `uevent_helper.sh` opens panda and DFU devices to all users, so a panda can be flashed without root.
- The kernel has an ADC interrupt fix, for voltage readings.
- There are more Python packages, with libzmq and the PortAudio and ALSA headers to build pyaudio (#643, #665).


# Known limitations

## No GPU drawing

Comma removed the Qualcomm GPU libraries and compiler (#782, #785).

- The screen, drive replay and StarPort's car view have no GPU fallback.
- New models must be compiled for Mesa with `DEV=QCOM:IR3`. Models that are already compiled still run.

## Removed by comma and not brought back

- IPA (#813, kernel #173) and SELinux (#820, kernel #175). StarPilot doesn't use them.
- systemd, udev and NetworkManager. Firefox in Arabesque needs `systemd-run`, so it isn't ported.