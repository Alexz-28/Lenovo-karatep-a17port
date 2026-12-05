#!/bin/bash
# Build the karatep 4.9 kernel. Tested toolchain: Ubuntu 24.04, GCC 13.3.
# Packages: gcc-aarch64-linux-gnu gcc-arm-linux-gnueabi bc bison flex libssl-dev libelf-dev device-tree-compiler python-is-python3
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
SRC="$ROOT/work/kernel"
OUT="$ROOT/work/out"
BASE=8d33d0471eb73a28f5351bb431ee4fa52534725f

if [ ! -d "$SRC/.git" ]; then
  git init -q "$SRC"
  git -C "$SRC" fetch --depth 1 https://github.com/pranayadmn/android_kernel_lenovo_msm8937-4.9 "$BASE"
  git -C "$SRC" checkout -q FETCH_HEAD
  git -C "$SRC" apply "$ROOT"/patches/*.patch
fi

M=(make -C "$SRC" -j"$(nproc)" O="$OUT" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- CROSS_COMPILE_ARM32=arm-linux-gnueabi-)
"${M[@]}" karatep-perf_defconfig
"${M[@]}" KCFLAGS=-w HOSTCFLAGS=-fcommon Image.gz-dtb
echo "Built: $OUT/arch/arm64/boot/Image.gz-dtb"
