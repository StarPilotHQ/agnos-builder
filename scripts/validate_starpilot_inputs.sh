#!/usr/bin/env bash
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." >/dev/null && pwd)"

sha256() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | awk '{print $1}'
  else
    shasum -a 256 "$1" | awk '{print $1}'
  fi
}

expect_hash() {
  local path="$1"
  local expected="$2"
  local actual
  actual="$(sha256 "$DIR/$path")"
  if [[ "$actual" != "$expected" ]]; then
    echo "starpilot input hash mismatch: $path" >&2
    echo "expected: $expected" >&2
    echo "actual:   $actual" >&2
    exit 1
  fi
}

version="$(tr -d '\n' < "$DIR/VERSION")"
[[ "$version" == "21.0.1" ]]
expect_hash userspace/graphics/raylib-c4/comma_deps_raylib-6.0.0.1.post122+starpilot.1-cp312-abi3-linux_aarch64.whl 60340617a5b0aa0d824e08090fa1d77828c903e27f3acda2fa626d5c9412c521
expect_hash userspace/root/usr/comma/setup c873ca17af90dcf48a2167f31942b53898aa50202cc9c81e637db98965808b0a
expect_hash userspace/root/usr/comma/reset da5b1cf0dfd3682dce8522ac0fed48fc468ff2d0b9f17506a7141b3bbea5271a
expect_hash userspace/root/usr/comma/updater db8d21217484fe81bfa738b38fb00ffce60c144a43cf054bdf2b2a0269addc19
expect_hash userspace/root/usr/comma/installer 91998163c02c39976eef1de7d09319dffd60a52ab2816ced11181f01e6307bf3
expect_hash userspace/root/usr/lib/firmware/amdgpu/gc_12_0_0_imu.bin.zst 9091ec887822b66b3e49b929a684a9c182057ff92340f2e7b84cba29156af3bf
expect_hash userspace/root/usr/lib/firmware/amdgpu/gc_12_0_0_me.bin.zst 0bf7d4b54ace8af59d5c99c289bbb1b8ce77d11114bb880df308be2c9d5e2638
expect_hash userspace/root/usr/lib/firmware/amdgpu/gc_12_0_0_mec.bin.zst b19544dc8138123d29d25b79116fc4354dd465640408f86c08a4c7ad6b1d32d4
expect_hash userspace/root/usr/lib/firmware/amdgpu/gc_12_0_0_pfp.bin.zst 06b2ba632fa1878a16b78d9734dc8211020d257c140202462f764a156e98daef
expect_hash userspace/root/usr/lib/firmware/amdgpu/gc_12_0_0_rlc.bin.zst c652022ab773a626da090fe448f4abd1775fdd92899bb68b6775c87f619a14b9
expect_hash userspace/root/usr/lib/firmware/amdgpu/psp_14_0_2_sos.bin.zst e81164f81e763d8de70539e7fdcc8ea58aa9b025cf9c95361a4c63bc791177f4
expect_hash userspace/root/usr/lib/firmware/amdgpu/sdma_7_0_0.bin.zst 68add1d0817164f4fde6fd971270e4652814558545cb2400a946004126986576
expect_hash userspace/root/usr/lib/firmware/amdgpu/smu_14_0_2.bin.zst b0a03edf1c7e5a171fafe0710165b6ce90540450d1cf00132d8f0033b6ad2099
expect_hash userspace/webrtc/patches/libdatachannel-build.patch 22bce5ba596589b3333ef7812ca9185a67ef3d772bfa2e90b8e2f411b105b525
expect_hash userspace/webrtc/patches/libjuice-zero-tiebreaker.patch 37273f1a52757b491a29af6652731504a135f4e3f672daa69846f04292d38958

for path in \
  userspace/root/etc/bluetooth/main.conf \
  userspace/root/usr/comma/networkd.py \
  userspace/root/etc/dbus-1/system.d/starpilot-bluetooth.conf \
  userspace/root/usr/comma/bluetooth-enabled \
  userspace/root/usr/comma/bluetooth-radio \
  userspace/webrtc/build_libdatachannel.sh \
  userspace/webrtc/check_ice.py; do
  [[ -f "$DIR/$path" ]]
done

services="$DIR/userspace/root/usr/comma/services.sh"
for service in dbus networkd bluetooth bluealsa starpilot-bluetooth-radio; do
  grep -Eq "^run_service background root $service " "$services"
done
grep -Fxq 'touch bluetooth/down bluealsa/down' "$services"
grep -Fxq 'function after_starpilot-bluetooth-radio { /usr/comma/bluetooth-radio cleanup; }' "$services"
grep -Fxq '11k_offload_enable_bitmask=0' "$DIR/userspace/root/usr/lib/firmware/wlan/qca_cld/WCNSS_qcom_cfg.ini"
# clients of the Galaxy hotspot go out over wlan0
if grep -Eq "^-A FORWARD .*wlan0" "$DIR/userspace/root/etc/iptables/rules.v4"; then echo "rules.v4 blocks the Galaxy hotspot" >&2; exit 1; fi
grep -Fxq 'SOURCE_REV="989d29a32968046a002b5b9deb7a00f5012c530c"' "$DIR/userspace/webrtc/build_libdatachannel.sh"
grep -Fxq 'RUN bash /tmp/agnos/webrtc/build_libdatachannel.sh /tmp/webrtc-wheels /usr/local/venv/bin/python' "$DIR/Dockerfile.agnos"
grep -Fxq 'COPY --from=agnos-compiler-webrtc /tmp/webrtc-wheels /tmp/agnos/webrtc-wheels' "$DIR/Dockerfile.agnos"
grep -Fxq '    $XDG_DATA_HOME/venv/bin/python /usr/comma/tests/webrtc_ice_check.py' "$DIR/Dockerfile.agnos"

for dependency in \
  'crcmod==1.7' \
  'pyserial==3.5' \
  'kaitaistruct==0.11' \
  'aiohttp==3.12.15' \
  'json-rpc==1.15.0' \
  'mapbox-earcut==1.0.3' \
  'onnx==1.18.0' \
  'opencv-python-headless==4.11.0.86' \
  'pyaudio==0.2.14' \
  'xattr==1.2.0' \
  'jeepney'; do
  grep -Fq "\"$dependency\"" "$DIR/userspace/uv/pyproject.toml"
done

if command -v uv >/dev/null 2>&1; then
  (cd "$DIR/userspace/uv" && uv lock --check)
fi

kernel_ref="$(git -C "$DIR/agnos-kernel-sdm845" rev-parse HEAD 2>/dev/null || true)"
[[ "$kernel_ref" == "8562f52b246ad589cd0053bd501f168a28da4fae" ]]

echo "StarPilot AGNOS inputs validated ($version, C3/Bluetooth, factory installer, WebRTC ICE fix)."

grep -Fxq "run_init mount_media" "$DIR/userspace/root/usr/comma/boot.sh"
grep -Fq "sudo chown comma: /data/media" "$DIR/userspace/root/usr/comma/comma.sh"
expect_hash userspace/recovery_raylib/__init__.py aaf8fd1f33a49f75c3437f476f8af9eb88116d05dd1fcf1dfe723f793dff62fa
expect_hash userspace/recovery_raylib/_backend.py b225028e1b9318dca15e5e6f02587c46490a4ab7b6d47bbbcd434d2ce6476129
expect_hash userspace/recovery_raylib/colors.py 6a760d1c196abffc61277147c7a918fa84181bf4fd73a28e21843b22a3b2900a
expect_hash userspace/recovery_raylib/enums.py f042c81a16644f4465131e2a5463da466d0ac35ab4685e8b74885bb299d702eb
expect_hash userspace/recovery_raylib/licenses/LICENSE.nanobind f305091a4e57805870b217a28ea4b1f16610eece8457d2370f822a9696b75836
expect_hash userspace/recovery_raylib/licenses/LICENSE.raylib 882a5a819cf562aa3583aae3af3f2211dda15c63de9fc8cc4b399a2f9e78d799
expect_hash userspace/recovery_raylib/licenses/LICENSE.robin-map 34bbaea469971f0274e5df342ae23d8f15267e279e8a50dc75ea0c5e969b5e2c
expect_hash userspace/root/usr/comma/agnos-apps.tar.xz eef22e568c7765a4542d78c3abc55301846c16bdd75ed9421a2b56bd368e2806
