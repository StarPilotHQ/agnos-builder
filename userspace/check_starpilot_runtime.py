#!/usr/bin/env python3
"""Check required image dependencies without opening display or audio devices."""
import ctypes
import importlib
import importlib.metadata
import importlib.util
import os
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory
from zipfile import ZipFile

assert Path('/VERSION').read_text().strip() == '21.0.2'
for name in ('crcmod', 'serial', 'kaitaistruct', 'capnp', 'aiohttp', 'jsonrpc', 'mapbox_earcut',
             'onnx', 'cv2', 'pyaudio', 'xattr', 'zmq', 'sentry_sdk', 'jeepney'):
  importlib.import_module(name)
assert importlib.metadata.version('pycapnp') == '2.3.0'
assert importlib.metadata.version('libusb1') == '3.1.0'
assert importlib.metadata.version('comma-deps-raylib') == '6.0.0.1.post122+starpilot.1'

for name in ('libzmq.so.5', 'libusb-1.0.so.0', 'libstdc++.so.6', 'libgcc_s.so.1', 'libc.so.6', 'libm.so.6', 'libzstd.so.1'):
  ctypes.CDLL(name)
for name in ('libcutils.so.0', 'liblog.so.0'):  # openpilot's DSP libraries need these
  ctypes.CDLL(name)
ffmpeg = importlib.import_module('ffmpeg')
for name in ('libavformat.so.61', 'libavcodec.so.61', 'libavutil.so.59'):
  ctypes.CDLL(str(Path(ffmpeg.LIB_DIR) / name))

for name in ('pyray', 'raylib_nb'):
  code = f'import {name} as r; v=r.Vector2(2,3); assert v.x==2 and v.y==3; c=r.Color(1,2,3,4); assert c.a==4'
  subprocess.run([sys.executable, '-I', '-c', code], env=dict(os.environ, RAYLIB_BACKEND='headless'),
                 check=True, timeout=30)

# Simulate the published zipapp entry point so Python runs the same .pth hook.
with TemporaryDirectory() as temp:
  updater = Path(temp) / 'updater'
  for legacy in (True, False):
    with ZipFile(updater, 'w') as archive:
      archive.writestr('__main__.py', "print('own updater')")
      archive.writestr('openpilot/system/ui/widgets/label.py', 'rl.GuiTextAlignment' if legacy else '')
    code = f"""
import os, runpy, sys
def execv(path, args):
  print('exec', path, *args[1:])
  sys.exit()
os.execv = execv
sys.argv = [{str(updater)!r}, 'agnos.py', 'agnos.json']
import importlib
sys.modules.pop('agnos_legacy_updater', None)
importlib.import_module('agnos_legacy_updater')
runpy.run_path(sys.argv[0], run_name='__main__')
"""
    result = subprocess.run([sys.executable, '-c', code], check=True, capture_output=True, text=True, timeout=30)
    assert result.stdout.strip() == ('exec /usr/comma/updater agnos.py agnos.json' if legacy else 'own updater'), result

for package in ('raylib', 'raylib_nb'):
  folder = Path(importlib.util.find_spec(package).origin).parent
  libraries = list(folder.glob('*comma*.so'))
  assert len(libraries) == 1, (package, libraries)
  result = subprocess.run(['ldd', str(libraries[0])], check=True, capture_output=True, text=True)
  assert 'not found' not in result.stdout, result.stdout

# the GPU's libraries are gone, so nothing may need them
for path in ('/usr/comma/installer', '/usr/comma/agnos-apps/raylib_nb/_raylib_comma.so'):
  needed = subprocess.run(['readelf', '-d', path], check=True, capture_output=True, text=True).stdout
  assert not any(name in needed for name in ('EGL', 'GLES', 'libgbm')), needed
  assert 'not found' not in subprocess.run(['ldd', path], check=True, capture_output=True, text=True).stdout, path

assert Path('/lib/firmware/qca').is_dir()
# networkd owns Wi-Fi, this would fight it
assert not Path('/usr/sbin/NetworkManager').exists()
for path in ('/usr/comma/bluetooth-radio', '/usr/comma/bluetooth-enabled', '/usr/libexec/bluetooth/bluetoothd',
             '/usr/bin/bluealsa', '/usr/bin/btattach', '/usr/bin/bluetoothctl', '/usr/bin/hciconfig', '/usr/sbin/rfkill',
             '/usr/bin/dbus-daemon', '/usr/bin/dbus-send', '/usr/sbin/wpa_supplicant',
             '/usr/sbin/dnsmasq', '/usr/bin/avahi-resolve', '/usr/bin/unshare'):
  assert os.access(path, os.X_OK), path
for name in ('bluetooth.conf', 'avahi-dbus.conf'):
  assert (Path('/etc/dbus-1/system.d') / name).is_file() or (Path('/usr/share/dbus-1/system.d') / name).is_file(), name
for name in ('setup', 'installer', 'reset', 'updater'):
  assert os.access(Path('/usr/comma') / name, os.X_OK), name
for backend in ('comma', 'headless'):
  code = """
from pathlib import Path
import sys
recovery = Path(sys.prefix) / 'share/starpilot-recovery'
sys.path.insert(0, str(recovery))
import raylib_nb
assert Path(raylib_nb.native.__file__).resolve().parent == recovery / 'raylib_nb'
assert callable(raylib_nb.cpu.screen)
"""
  subprocess.run([sys.executable, '-I', '-c', code],
                 env=dict(os.environ, RAYLIB_BACKEND=backend), check=True, timeout=30)

for name in ('setup', 'reset', 'updater'):
  for model in ('tici', 'tizi', 'mici'):
    code = """
import importlib, os, site, sys
from pathlib import Path
import tempfile
from types import SimpleNamespace
from unittest.mock import patch
archive, name, model = sys.argv[1:]
recovery = Path(sys.prefix) / 'share/starpilot-recovery'
sys.path[:0] = [archive, str(recovery)]
from openpilot.common.hardware import HARDWARE
HARDWARE.get_device_type = lambda: model
module = importlib.import_module('openpilot.system.ui.' + name)
assert callable(module.main)
if name == 'setup':
  ui = importlib.import_module('openpilot.system.ui.' + ('mici' if model == 'mici' else 'tici') + '_setup')
  HARDWARE.get_serial = lambda: 'test-serial'
  installer_urls = (
    (ui.OPENPILOT_URL, '21'),
    ('https://installer.comma.ai/StarPilotHQ/stable', '21'),
    ('https://openpilot-test.comma.ai', '21'),
    ('https://example.invalid/install', '21.0.2'),
  )

  class StopBeforeDownload(BaseException):
    pass

  for url, version in installer_urls:
    with (
      tempfile.TemporaryDirectory() as temp,
      patch.object(tempfile, 'tempdir', temp),
      patch.object(ui.urllib.request, 'urlopen', side_effect=StopBeforeDownload) as fetch,
    ):
      try:
        ui.Setup._download_thread(SimpleNamespace(download_url=url))
      except StopBeforeDownload:
        pass
      request = fetch.call_args.args[0]
      assert request.full_url == url
      assert request.get_header('User-agent') == f'AGNOSSetup-{version}'
      assert request.get_header('X-openpilot-device-type') == model
import raylib_nb
assert Path(raylib_nb.__file__).resolve().parent == recovery / 'raylib_nb'
assert Path(raylib_nb.native.__file__).resolve().parent == recovery / 'raylib_nb'
allowed = [os.path.realpath(p) for p in (archive, sys.prefix, sys.base_prefix, *site.getsitepackages())]
outside = [n for n, m in list(sys.modules.items()) if getattr(m, '__file__', None)
           and not (n == 'sitecustomize' and os.path.realpath(m.__file__) == os.path.realpath('/usr/lib/python3.12/sitecustomize.py'))
           and not any(os.path.realpath(m.__file__).startswith(p + os.sep) for p in allowed)]
assert not outside, outside
"""
    subprocess.run([sys.executable, '-I', '-B', '-c', code, '/usr/comma/' + name, name, model],
                   cwd='/tmp', env=dict(os.environ, SCALE='1', PWD='/tmp', PYTHONDONTWRITEBYTECODE='1'),
                   check=True, timeout=30)
print('StarPilot image runtime and nine standalone recovery imports passed; no display, audio or reset actions.')
