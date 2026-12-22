"""The shared Ubuntu 22.04 build image: its tag, its build and the options a consumer runs it with.

    uv run --no-project python <checkout>/ubuntu_build_image.py tag
    uv run --no-project python <checkout>/ubuntu_build_image.py ensure [--engine podman|docker]

The tag is the content hash of the Containerfile, so every project pinning the same revision of this
repository runs the same image and builds it at most once. `ensure` builds the image only when no image
carries its tag and prints the tag. Consumers import `ensure` and `run_options` instead of running this file.
Standard library only.
"""

from __future__ import annotations

import argparse
import hashlib
import os
import subprocess
import sys
from collections.abc import Sequence
from pathlib import Path

CONTAINERFILE = Path(__file__).resolve().with_name("Containerfile")
IMAGE = "localhost/ubuntu-build"
ENGINES = ("podman", "docker")
# The image's ccache is older than the host's, so it keeps a cache of its own.
COMPILE_CACHE = Path.home() / ".cache" / "ubuntu-build-image" / "ccache"


class BuildImageError(RuntimeError):
    """The image could not be built."""


def tag() -> str:
    return f"{IMAGE}:{hashlib.sha256(CONTAINERFILE.read_bytes()).hexdigest()[:12]}"


def ensure(engine: str) -> str:
    """The image's tag, after building it if the engine has no image under that tag."""
    image = tag()
    if subprocess.run([engine, "image", "inspect", image], capture_output=True, check=False).returncode == 0:
        return image
    # The Containerfile's apt cache mounts need BuildKit under docker.
    environment = {**os.environ, "DOCKER_BUILDKIT": "1"}
    command = [engine, "build", "-t", image, "-f", str(CONTAINERFILE), str(CONTAINERFILE.parent)]
    print(f"[ubuntu-build-image] {' '.join(command)}", flush=True)
    if subprocess.run(command, env=environment, check=False).returncode != 0:
        raise BuildImageError(f"{engine} build of {image} failed")
    return image


def run_options(engine: str) -> list[str]:
    """`run` options that keep the host user's ownership of mounted checkouts and mount the compile cache."""
    COMPILE_CACHE.mkdir(parents=True, exist_ok=True)
    cache = ["-v", f"{COMPILE_CACHE}:{COMPILE_CACHE}", "-e", f"CCACHE_DIR={COMPILE_CACHE}",
             "-e", f"CCACHE_BASEDIR={Path.home()}", "-e", "CCACHE_NOHASHDIR=1", "-e", "CCACHE_MAXSIZE=15G"]
    if engine == "podman":
        # SELinux labels are left alone instead of relabelling the checkouts.
        return ["--userns=keep-id", "--security-opt", "label=disable", *cache]
    return ["--user", f"{os.getuid()}:{os.getgid()}", *cache]


def main(argv: Sequence[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("tag", help="print the image tag this revision builds")
    build = commands.add_parser("ensure", help="build the image if missing, then print its tag")
    build.add_argument("--engine", choices=ENGINES, default="podman")
    args = parser.parse_args(argv)
    try:
        print(ensure(args.engine) if args.command == "ensure" else tag())
    except BuildImageError as error:
        print(f"REFUSED: {error}", file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
