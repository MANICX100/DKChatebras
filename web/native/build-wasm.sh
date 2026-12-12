#!/usr/bin/env bash
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUT="${DIR}/../../dkmd.wasm"

zig test "${DIR}/src/tests.zig"

zig build-exe \
  -target wasm32-freestanding \
  -O ReleaseFast \
  -fno-entry \
  -rdynamic \
  -fstrip \
  --stack 131072 \
  -femit-bin="${OUT}" \
  "${DIR}/src/wasm.zig"

ls -lh "${OUT}"
