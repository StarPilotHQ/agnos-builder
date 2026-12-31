#!/usr/bin/env python3
"""Packs setup, reset and updater from a commaai/openpilot checkout with its submodules and LFS files.

usage: pack_apps.py <openpilot checkout> <output directory>
"""
from pathlib import Path, PurePosixPath
import sys
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

DIRS = {'openpilot': 'openpilot', 'opendbc_repo/opendbc': 'opendbc'}
EXTS = {'.png', '.py', '.ttf', '.otf', '.capnp', '.json', '.mo', '.po'}
EXCLUDE = 'openpilot/selfdrive/assets/training'
MAIN = """from pathlib import Path
import sys
recovery = Path(sys.prefix) / 'share/starpilot-recovery'
if not (recovery / 'raylib_nb').is_dir():
  raise RuntimeError('Recovery graphics package is missing')
sys.path.insert(0, str(recovery))
from openpilot.system.ui.{app} import main
main()
"""


def pack(source: Path, output: Path, app: str) -> None:
  folders = set()

  def add(name: str, data: bytes) -> None:
    for parent in reversed(PurePosixPath(name).parents[:-1]):  # Python only finds packages without an __init__.py by these
      if parent not in folders:
        folders.add(parent)
        archive.writestr(ZipInfo(f'{parent}/'), b'')
    info = ZipInfo(name)  # a fixed date, so the same checkout gives the same file
    info.compress_type = ZIP_DEFLATED
    info.external_attr = 0o644 << 16
    archive.writestr(info, data)

  with output.open('wb') as file:
    file.write(b'#!/usr/bin/env python3\n')
    with ZipFile(file, 'w') as archive:
      add('__main__.py', MAIN.format(app=app).encode())
      for folder, package in DIRS.items():
        for path in sorted((source / folder).rglob('*')):
          name = f'{package}/{path.relative_to(source / folder)}'
          if path.suffix not in EXTS or not path.is_file() or name.startswith(EXCLUDE):
            continue
          data = path.read_bytes()
          if data.startswith(b'version https://git-lfs'):
            raise SystemExit(f'{path} is an LFS pointer, run git lfs pull')
          add(name, data)
  output.chmod(0o755)


if __name__ == '__main__':
  for app in ('setup', 'reset', 'updater'):
    pack(Path(sys.argv[1]), Path(sys.argv[2]) / app, app)
