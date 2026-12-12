#!/usr/bin/env bash
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
JNI_OUT="${DIR}/../app/src/main/jniLibs"

# 1. Run Zig unit tests on host with leak detection
zig test "${DIR}/src/tests.zig"

# 2. Build zero-dependency, 16KB-aligned, stripped native JNI libraries for all 4 Android ABIs
build_abi() {
  local abi="$1"
  local target="$2"
  shift 2
  local out_dir="${JNI_OUT}/${abi}"
  mkdir -p "${out_dir}"
  zig build-lib \
    -dynamic \
    -target "${target}" \
    "$@" \
    -O ReleaseFast \
    -fstrip \
    -fPIC \
    -z max-page-size=16384 \
    -fsoname=libdkmd.so \
    -femit-bin="${out_dir}/libdkmd.so" \
    "${DIR}/src/jni.zig"
  ls -lh "${out_dir}/libdkmd.so"
}

build_abi arm64-v8a aarch64-linux-none
build_abi armeabi-v7a arm-linux-none -mcpu=baseline+v7a
build_abi x86_64 x86_64-linux-none
build_abi x86 x86-linux-none
