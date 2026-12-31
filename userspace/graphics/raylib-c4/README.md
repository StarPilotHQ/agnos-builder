# C4 Raylib package for AGNOS

This wheel targets AGNOS 21.0.1 (AArch64, glibc 2.39).
The base is comma-deps-raylib 6.0.0.1.post122 from PyPI,
SHA-256 78648cd6de33134592aa52e7ecdf373bb7f88e0ae772988cd17fec0f4c710bf8.
The replacement nanobind backends use commaai/raylib commit
7f6bd1009ec2b778e452b1b65c7db6f1fab0a5fe with renderer.patch (git apply --unidiff-zero) and nanobind 3.1.0.
Build with Python 3.12, GCC and the AGNOS userspace and DRM headers,
RAYLIB_BACKENDS=comma,headless, and setup.py build_ext. The wheel retains
the upstream Python API, CFFI backends and license files. It replaces only
the two nanobind backends and regenerates WHEEL, METADATA and RECORD.
