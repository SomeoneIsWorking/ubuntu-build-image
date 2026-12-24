# The shared Ubuntu 22.04 build host: the oldest LTS the AppImage catalog runs on, so a package
# built here needs glibc 2.35 at most. ubuntu_build_image.py tags it by this file's hash.
# Stable layers come first; every download is pinned by digest or sha256.
FROM mirror.gcr.io/library/ubuntu:22.04@sha256:b000e69a50ff940390233025e7a337fb8469b509e2334fa4d018ac30f3e18cdb
ENV DEBIAN_FRONTEND=noninteractive
# Downloaded packages stay in the cache mounts below instead of each layer.
RUN rm -f /etc/apt/apt.conf.d/docker-clean \
    && echo 'Binary::apt::APT::Keep-Downloaded-Packages "true";' > /etc/apt/apt.conf.d/keep-cache
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked \
    --mount=type=cache,target=/var/lib/apt/lists,sharing=locked \
    apt-get update && apt-get install -y --no-install-recommends \
        binutils ca-certificates ccache curl desktop-file-utils file git gnupg make ninja-build \
        patch pkg-config python3 xz-utils zsync \
        libc6-dev libstdc++-12-dev libbz2-dev zlib1g-dev libssl-dev \
        libx11-dev libxext-dev libxrandr-dev libxcursor-dev libxi-dev libxfixes-dev \
        libxss-dev libxtst-dev libxkbcommon-dev libwayland-dev wayland-protocols \
        libdecor-0-dev libegl-dev libgl-dev libglu1-mesa-dev libopengl-dev libvulkan-dev \
        libasound2-dev libpulse-dev libpipewire-0.3-dev libudev-dev libdbus-1-dev \
        libdrm-dev libgbm-dev libibus-1.0-dev libusb-1.0-0-dev

# Clang 20 and libc++ from apt.llvm.org; the archive key is pinned by sha256.
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked \
    --mount=type=cache,target=/var/lib/apt/lists,sharing=locked \
    curl -fsSL --retry 5 --retry-all-errors -o /tmp/llvm.key https://apt.llvm.org/llvm-snapshot.gpg.key \
    && echo "8b2a587ffd672c4687e7581dad4b2f6c1bb2ad6b480cd9771ba2ff48e0b8c75d  /tmp/llvm.key" | sha256sum -c - \
    && gpg --dearmor -o /usr/share/keyrings/llvm.gpg /tmp/llvm.key && rm /tmp/llvm.key \
    && echo "deb [signed-by=/usr/share/keyrings/llvm.gpg] http://apt.llvm.org/jammy/ llvm-toolchain-jammy-20 main" \
        > /etc/apt/sources.list.d/llvm.list \
    && apt-get update && apt-get install -y --no-install-recommends \
        clang-20 lld-20 libc++-20-dev libc++abi-20-dev

ARG UV_VERSION=0.10.12
ARG UV_SHA256=adccf40b5d1939a5e0093081ec2307ea24235adf7c2d96b122c561fa37711c46
RUN curl -fsSL --retry 5 --retry-all-errors -o /tmp/uv.tar.gz \
        "https://github.com/astral-sh/uv/releases/download/${UV_VERSION}/uv-x86_64-unknown-linux-musl.tar.gz" \
    && echo "${UV_SHA256}  /tmp/uv.tar.gz" | sha256sum -c - \
    && tar -xzf /tmp/uv.tar.gz -C /usr/local/bin --strip-components=1 \
    && rm /tmp/uv.tar.gz

# 22.04's CMake is 3.22; consumers need 3.24 or newer.
ARG CMAKE_VERSION=3.31.6
ARG CMAKE_SHA256=5a1133ff103c71eb5120e2cc3de922733e7d8a26a98ae716397e8676adb367bf
RUN curl -fsSL --retry 5 --retry-all-errors -o /tmp/cmake.tar.gz \
        "https://github.com/Kitware/CMake/releases/download/v${CMAKE_VERSION}/cmake-${CMAKE_VERSION}-linux-x86_64.tar.gz" \
    && echo "${CMAKE_SHA256}  /tmp/cmake.tar.gz" | sha256sum -c - \
    && tar -xzf /tmp/cmake.tar.gz -C /usr/local --strip-components=1 \
    && rm /tmp/cmake.tar.gz && cmake --version

# 22.04 packages no glslc; the LunarG Vulkan SDK's build needs glibc 2.34.
ARG VULKAN_SDK_VERSION=1.4.341.1
ARG VULKAN_SDK_SHA256=3bf0f762afb6c79bc6a9d9fb5998745ccff928800a29619b501ed9de7fd9789b
RUN curl -fsSL --retry 5 --retry-all-errors -o /tmp/vulkansdk.tar.xz \
        "https://sdk.lunarg.com/sdk/download/${VULKAN_SDK_VERSION}/linux/vulkansdk-linux-x86_64-${VULKAN_SDK_VERSION}.tar.xz" \
    && echo "${VULKAN_SDK_SHA256}  /tmp/vulkansdk.tar.xz" | sha256sum -c - \
    && tar -xJf /tmp/vulkansdk.tar.xz -C /usr/local/bin --strip-components=3 "${VULKAN_SDK_VERSION}/x86_64/bin/glslc" \
    && rm /tmp/vulkansdk.tar.xz && glslc --version

# Consumers mount their checkouts, owned by the host user.
RUN git config --system --add safe.directory '*'
# Builds that name the compiler unversioned get Clang 20.
RUN ln -s /usr/bin/clang-20 /usr/local/bin/clang && ln -s /usr/bin/clang++-20 /usr/local/bin/clang++
ENV CC=clang-20 CXX=clang++-20 UV_FROZEN=1 PYTHONDONTWRITEBYTECODE=1
# Every CMake compile goes through ccache; run_options mounts the cache.
ENV CMAKE_C_COMPILER_LAUNCHER=ccache CMAKE_CXX_COMPILER_LAUNCHER=ccache

# Assembler for FFmpeg and other x86 media libraries.
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked \
    --mount=type=cache,target=/var/lib/apt/lists,sharing=locked \
    apt-get update && apt-get install -y --no-install-recommends nasm

# Qt from source and PCSX2 (AVPE).
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked \
    --mount=type=cache,target=/var/lib/apt/lists,sharing=locked \
    apt-get update && apt-get install -y --no-install-recommends \
        extra-cmake-modules libaio-dev libcurl4-openssl-dev libevdev-dev libfontconfig-dev libfreetype-dev \
        libharfbuzz-dev libpcap-dev libx11-xcb-dev libxkbcommon-x11-dev libxcb1-dev libxcb-composite0-dev \
        libxcb-cursor-dev libxcb-damage0-dev libxcb-glx0-dev libxcb-icccm4-dev libxcb-image0-dev \
        libxcb-keysyms1-dev libxcb-present-dev libxcb-randr0-dev libxcb-render-util0-dev libxcb-render0-dev \
        libxcb-shape0-dev libxcb-shm0-dev libxcb-sync-dev libxcb-util-dev libxcb-xfixes0-dev libxcb-xinput-dev \
        libxcb-xkb-dev

# LLVM's own objcopy, for programs of other processors that are carried inside a build.
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked \
    --mount=type=cache,target=/var/lib/apt/lists,sharing=locked \
    apt-get update && apt-get install -y --no-install-recommends llvm-20
