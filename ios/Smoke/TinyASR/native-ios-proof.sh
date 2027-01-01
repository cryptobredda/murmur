#!/usr/bin/env bash
# Standalone native simulator feasibility test. Never runs or alters production Murmur.
set -Eeuo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
OUT="$(cd "$HERE/../.." && pwd)/tinyasr-output"
mkdir -p "$OUT"
WORK="$(mktemp -d "${RUNNER_TEMP:-/tmp}/murmur-tinyasr.XXXXXX")"
stage(){ printf '%s %s\n' "$(date -u +%FT%TZ)" "$*" | tee -a "$OUT/stages.txt"; }
trap 'rc=$?; stage "FAILED line=$LINENO status=$rc"; exit "$rc"' ERR
stage toolchain
{ uname -m; xcodebuild -version; rustc --version; cargo --version; } | tee "$OUT/toolchain.txt"
[[ "$(uname -m)" == arm64 ]]
python3 "$HERE/fetch.py" "$WORK" | tee "$OUT/download.log"
cp "$WORK/pins-verified.json" "$OUT/"
# Rust uses no crates.io dependency for this pin. Only add the official target, if absent.
if ! rustup target list --installed | grep -Fxq aarch64-apple-ios-sim; then rustup target add aarch64-apple-ios-sim; fi
stage rust-build
CARGO_TARGET_DIR="$WORK/target" cargo build --manifest-path "$WORK/source/Cargo.toml" --offline --release --lib --features c-api --target aarch64-apple-ios-sim > "$OUT/rust.log" 2>&1 || { tail -n 100 "$OUT/rust.log"; exit 1; }
LIB="$WORK/target/aarch64-apple-ios-sim/release/libtinyasr.a"
test -s "$LIB"; lipo -info "$LIB" | tee -a "$OUT/toolchain.txt"
# Generate the same original fictional phrase as the existing Apple Speech failure test.
say -r 145 -o "$WORK/synthetic.aiff" "The blue notebook has seven pages. Please check the second calendar entry."
afconvert -f WAVE -d LEI16@16000 -c 1 "$WORK/synthetic.aiff" "$WORK/synthetic.wav"
python3 "$HERE/../speech_evidence.py" fixture "$WORK/synthetic.wav" "$OUT/fixture.json"
stage native-link
APP="$WORK/TinyASRQA.app"; mkdir "$APP"
cat > "$APP/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>TinyASRQA</string>
<key>CFBundleIdentifier</key><string>xyz.zyralabs.murmur.tinyasrqa</string>
<key>CFBundleName</key><string>TinyASRQA</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.1</string>
<key>CFBundleVersion</key><string>1</string>
<key>MinimumOSVersion</key><string>17.0</string>
<key>CFBundleSupportedPlatforms</key><array><string>iPhoneSimulator</string></array>
<key>UIDeviceFamily</key><array><integer>1</integer></array>
<key>UILaunchScreen</key><dict/>
</dict></plist>
PLIST
SDK="$(xcrun --sdk iphonesimulator --show-sdk-path)"
xcrun --sdk iphonesimulator clang -target arm64-apple-ios17.0-simulator -isysroot "$SDK" -fobjc-arc -O2 -I "$WORK/source/include" "$HERE/Harness.m" "$LIB" -framework Foundation -framework UIKit -framework AVFoundation -framework Security -framework CoreFoundation -liconv -lresolv -Wl,-dead_strip -o "$APP/TinyASRQA" > "$OUT/link.log" 2>&1 || { tail -n 100 "$OUT/link.log"; exit 1; }
cp "$WORK/synthetic.wav" "$WORK/english.tzf" "$WORK/silero_vad.onnx" "$APP/"
file "$APP/TinyASRQA" | tee -a "$OUT/toolchain.txt"
xcrun vtool -show-build "$APP/TinyASRQA" > "$OUT/build-platform.txt"
grep -qi 'IOSSIMULATOR' "$OUT/build-platform.txt"
codesign --force --sign - --timestamp=none "$APP" >> "$OUT/link.log" 2>&1
stage simulator-select
xcrun simctl list devices available -j > "$OUT/available-devices.json"
SIM="$(python3 - "$OUT/available-devices.json" <<'PY'
import json,sys
def version(runtime):
    return tuple(map(int,runtime.rsplit('iOS-',1)[-1].split('-'))) if 'iOS-' in runtime else (0,)
for runtime, devices in sorted(json.load(open(sys.argv[1]))['devices'].items(),key=lambda pair: version(pair[0]),reverse=True):
    if version(runtime)<(17,):continue
    candidates=[d for d in devices if d['name'].startswith('iPhone') and d.get('isAvailable',False)]
    if candidates:
        candidates.sort(key=lambda d: ('Pro Max' in d['name'],d['name']),reverse=True)
        print(candidates[0]['udid']);sys.exit(0)
raise SystemExit('No supported iOS 17+ simulator')
PY
)"
python3 "$HERE/../boot_simulator.py" "$SIM" "$OUT/boot.log"
stage native-install
ID=xyz.zyralabs.murmur.tinyasrqa
xcrun simctl install "$SIM" "$APP"
xcrun simctl launch "$SIM" "$ID" | tee "$OUT/launch.log"
DATA="$(xcrun simctl get_app_container "$SIM" "$ID" data)"
INSTALLED="$(xcrun simctl get_app_container "$SIM" "$ID" app)"
for _ in {1..120}; do [[ -s "$DATA/Documents/result.json" ]] && break;sleep 1;done
[[ -s "$DATA/Documents/result.json" ]] || { stage no-result; exit 1; }
cp "$DATA/Documents/result.json" "$OUT/native-result.json"
python3 - "$HERE/.." "$OUT/fixture.json" "$OUT/native-result.json" "$INSTALLED/synthetic.wav" "$DATA/Documents/retained.wav" "$OUT/result.json" <<'PY'
import sys,json,pathlib,hashlib
sys.path.insert(0,sys.argv[1]);from speech_evidence import word_error_rate
f=json.load(open(sys.argv[2]));r=json.load(open(sys.argv[3]));r['reference']=f['reference'];r['WER']=word_error_rate(f['reference'],r.get('raw',''));r['sourceWavUnchanged']=hashlib.sha256(pathlib.Path(sys.argv[4]).read_bytes()).hexdigest()==f['sha256'];retained=pathlib.Path(sys.argv[5]);r['retainedWavUnchanged']=retained.is_file() and hashlib.sha256(retained.read_bytes()).hexdigest()==f['sha256'];r['expectedFrames']=f['frames'];r['pass']=r.get('api')==10 and r.get('status')=='complete' and r.get('frames')==f['frames'] and r['sourceWavUnchanged'] and r['retainedWavUnchanged'] and r['WER']<=.4
pathlib.Path(sys.argv[6]).write_text(json.dumps(r,indent=2));print(json.dumps(r,indent=2));assert r['pass'],'Native English TinyASR feasibility failed; not a production integration'
PY
stage native-qa-pass