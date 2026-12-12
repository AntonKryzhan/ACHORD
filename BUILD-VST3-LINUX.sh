#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
export CC="${CC:-gcc}"
sh ./build-linux.sh
out='dist/vst3-linux/ACHORD.vst3/Contents/x86_64-linux'
mkdir -p "$out"
"$CC" -std=gnu11 -O2 -Wall -Wextra -Werror -Wno-unused-function -fPIC -shared -Iinclude -o "$out/ACHORD.so" vst3/bridge.c -Ldist/linux-x86_64 -lchordlive -Wl,-rpath,'$ORIGIN' -lm
cp dist/linux-x86_64/libchordlive.so "$out/"
python3 tests/vst3/test_host.py "$out/ACHORD.so"
echo "VST3 Linux bundle: $out"
