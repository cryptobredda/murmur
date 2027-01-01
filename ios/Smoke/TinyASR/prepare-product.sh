#!/usr/bin/env bash
# Reproducible candidate build assets; no source/model weights committed to this branch.
set -Eeuo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
IOS="$(cd "$HERE/../.." && pwd)"
VENDOR="$IOS/Vendor"
WORK="$(mktemp -d "${RUNNER_TEMP:-/tmp}/murmur-tinyasr-product.XXXXXX")"
mkdir -p "$VENDOR/ModelResources" "$VENDOR/Headers" "$IOS/speech-output"
if [[ -e "$VENDOR/TinyASR.xcframework" ]]; then echo 'Generated framework already exists; use a clean checkout or remove only this generated directory.' >&2;exit 1;fi
python3 "$HERE/fetch.py" "$WORK" | tee "$IOS/speech-output/tinyasr-pins.json"
[[ "$(uname -m)" == arm64 ]]
export IPHONEOS_DEPLOYMENT_TARGET=17.0
for target in aarch64-apple-ios-sim aarch64-apple-ios; do
  if ! rustup target list --installed | grep -Fxq "$target"; then rustup target add "$target";fi
  CARGO_TARGET_DIR="$WORK/target" cargo build --manifest-path "$WORK/source/Cargo.toml" --offline --release --lib --features c-api --target "$target" > "$IOS/speech-output/rust-$target.log" 2>&1 || { tail -n 100 "$IOS/speech-output/rust-$target.log";exit 1; }
  lipo -info "$WORK/target/$target/release/libtinyasr.a"
done
cp "$WORK/source/include/tinyasr.h" "$VENDOR/Headers/"
xcodebuild -create-xcframework \
  -library "$WORK/target/aarch64-apple-ios-sim/release/libtinyasr.a" -headers "$VENDOR/Headers" \
  -library "$WORK/target/aarch64-apple-ios/release/libtinyasr.a" -headers "$VENDOR/Headers" \
  -output "$VENDOR/TinyASR.xcframework" > "$IOS/speech-output/xcframework.log" 2>&1
cp "$WORK/english.tzf" "$WORK/silero_vad.onnx" "$VENDOR/ModelResources/"
cp "$WORK/source/LICENSE" "$VENDOR/ModelResources/TinyASR-runtime-LICENSE.txt"
python3 - "$VENDOR/ModelResources" <<'PY'
from pathlib import Path
import urllib.request,hashlib,sys
folder=Path(sys.argv[1])
rows=[('TinyASR-model-LICENSE.txt','https://huggingface.co/TelegramMessenger/TinyASR/raw/e536ec4abc61625b162a37275b9bdb6b23c1cc5d/LICENSE',11357,'58d1e17ffe5109a7ae296caafcadfdbe6a7d176f0bc4ab01e12a689b0499d8bd'),('Silero-VAD-LICENSE.txt','https://raw.githubusercontent.com/snakers4/silero-vad/caddb3b7ce1dee88a14d5621a0e9a8fdeb2c2c48/LICENSE',1075,'2e63e9a38b6e8fc0c7bc37ce174caca1862870856c6daf5697cfb785e925520b')]
for name,url,size,digest in rows:
  with urllib.request.urlopen(url,timeout=30) as response:data=response.read(size+1)
  assert len(data)==size and hashlib.sha256(data).hexdigest()==digest,name
  (folder/name).write_bytes(data)
PY
