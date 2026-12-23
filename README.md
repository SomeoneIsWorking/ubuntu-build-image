# ubuntu-build-image

The one Ubuntu 22.04 build image every SomeoneIsWorking project builds its Linux release (AppImage) and
other Ubuntu-hosted tools in. A package built here needs glibc 2.35 at most, the AppImage catalog's floor.

- `Containerfile`: the image. Dependency installs come first in cached layers, apt downloads go through
  cache mounts, and every download is pinned by digest or sha256. Something only one project needs is
  added here, never to a copy of the image.
- `ubuntu_build_image.py`: the image's tag (`localhost/ubuntu-build:<hash>`, the content hash of the
  Containerfile), `ensure(engine)` to build it when no image carries that tag, and `run_options(engine)`
  for mounting a checkout with the host user's ownership and the compile cache
  (`~/.cache/ubuntu-build-image/ccache`), which every CMake compile in the image goes through. Standard
  library only.

A project pins this repository by exact revision like its other shared repositories, imports
`ubuntu_build_image` from the checkout and runs its build with `ensure(engine)`'s tag. Projects on the
same revision share one image; moving a pin to a new revision builds that revision's image once.

```
uv run --no-project python ubuntu_build_image.py --help
```

Contents: compilers clang-20/lld-20 with libc++ 20 and libstdc++ 12, CMake 3.31, Ninja, NASM, uv, glslc, zsync,
desktop-file-utils, and the X11, Wayland, GL/EGL/Vulkan, audio, udev and D-Bus development headers SDL3
builds against. `CC`/`CXX` default to clang-20, and `clang`/`clang++` name it too; per-project flags are passed by the consumer at `run`.

This repository's code is MIT (`LICENSE`). Built with AI assistance (Claude and other LLMs).
