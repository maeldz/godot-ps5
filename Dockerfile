# Same toolchain as the native-ps5-build job of Yahballon/tmp_lap (ubuntu-24.04, amd64).
FROM --platform=linux/amd64 ubuntu:24.04
RUN apt-get update && apt-get install -y --no-install-recommends \
      clang-18 llvm-18 lld-18 libclang-rt-18-dev ninja-build scons git make pkg-config python3 unzip wget curl \
      ca-certificates rsync xz-utils file patch \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /work
