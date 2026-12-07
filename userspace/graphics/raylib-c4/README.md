# C4 Raylib package for AGNOS

This wheel targets AGNOS 20.8.3 (AArch64, glibc 2.39).
The base is comma-deps-raylib 6.0.0.1.post116 from PyPI,
SHA-256 06b53da85f92857c1aaade5ee3cf66dafc89c21ae2ade1d636515904d7737e1e.
The replacement nanobind backends use commaai/raylib commit
eed079308644246c9655b74422c1a4cec26d65c1 with renderer.patch (git apply --unidiff-zero) and nanobind 3.1.0.
Build with Python 3.12, GCC and the AGNOS userspace and DRM headers,
RAYLIB_BACKENDS=comma,headless, and setup.py build_ext. The wheel retains
the upstream Python API, CFFI backends and license files. It replaces only
the two nanobind backends and regenerates WHEEL, METADATA and RECORD.
