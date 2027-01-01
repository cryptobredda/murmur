#!/usr/bin/env bash
# QA only. Actual unmodified product's Reprocess saved audio route on a disposable iOS simulator.
set -Eeuo pipefail
cd "$(dirname "$0")/.."
OUT="$PWD/speech-output"
DERIVED="$PWD/speech-derived"
mkdir -p "$OUT"
stage() { printf '%s %s\n' "$(date -u +%FT%TZ)" "$1" | tee -a "$OUT/stages.txt"; }
trap 'rc=$?; stage "FAILED line=$LINENO status=$rc"; exit "$rc"' ERR
stage "toolchain"
xcodebuild -version > "$OUT/toolchain.txt"
xcrun simctl list devices available -j > "$OUT/available-devices.json"
read -r UDID MODEL_RUNTIME < <(python3 - "$OUT/available-devices.json" <<'PY'
import json,sys
data=json.load(open(sys.argv[1]))
for runtime,devices in sorted(data["devices"].items(),key=lambda p:tuple(map(int,p[0].split("iOS-")[-1].split("-"))) if "iOS-" in p[0] else (),reverse=True):
    if "iOS-26-" not in runtime: continue
    for model in ["iPhone 17 Pro Max","iPhone 16 Pro Max","iPhone 16 Plus","iPhone 15 Pro Max"]:
        for d in devices:
            if d["name"]==model and d.get("isAvailable",False):
                print(d["udid"],model+" / "+runtime);sys.exit(0)
sys.exit("No compatible iOS 26 simulator")
PY
)
echo "Selected $MODEL_RUNTIME" | tee -a "$OUT/toolchain.txt"
stage "fixture-start"
# Validate the fictional audio before boot/build to retain usable evidence even
# if the simulator infrastructure later times out.
say -r 145 -o "$OUT/synthetic.aiff" "The blue notebook has seven pages. Please check the second calendar entry."
afconvert -f WAVE -d LEI16@16000 -c 1 "$OUT/synthetic.aiff" "$OUT/synthetic.wav"
python3 Smoke/speech_evidence.py fixture "$OUT/synthetic.wav" "$OUT/fixture.json"
stage "fixture-validated"
stage "build-start"
xcodebuild -project Murmur.xcodeproj -scheme Murmur -configuration Debug -sdk iphonesimulator -destination "platform=iOS Simulator,id=$UDID" -derivedDataPath "$DERIVED" -parallel-testing-enabled NO build-for-testing > "$OUT/build.log" 2>&1 || { tail -n 100 "$OUT/build.log"; exit 1; }
APP="$DERIVED/Build/Products/Debug-iphonesimulator/Murmur.app"
ID="$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$APP/Info.plist")"
[[ "$ID" == "xyz.zyralabs.murmur" ]]
python3 - "$APP" "$OUT/bundled-assets.json" <<'PY2'
import pathlib,hashlib,json,sys
app=pathlib.Path(sys.argv[1]); expected={'english.tzf':(38257705,'78ab8bfdf294829dcc804ec9403283bb9ce4e69483ea59812c49ea5934b7ee69'),'silero_vad.onnx':(2204103,'f6f4407b41e05e277e7f5cfd9b9ae957b1dfe763c6076a934734c0b448e09b31')}
result={}
for name,(size,digest) in expected.items():
    path=app/name;data=path.read_bytes();actual=hashlib.sha256(data).hexdigest();assert len(data)==size and actual==digest,name;result[name]={'bytes':len(data),'sha256':actual}
for name in ('TinyASR-runtime-LICENSE.txt','TinyASR-model-LICENSE.txt','Silero-VAD-LICENSE.txt'):
    path=app/name;assert path.is_file() and path.stat().st_size>100,name;result[name]={'bytes':path.stat().st_size}
pathlib.Path(sys.argv[2]).write_text(json.dumps(result,indent=2));print(json.dumps(result,indent=2))
PY2
stage "build-verified"
# Bound boot so runner cancellation cannot be confused with app failure.
stage "boot-start"
python3 Smoke/boot_simulator.py "$UDID" "$OUT/boot.log"
stage "boot-verified"
stage "install-start"
xcrun simctl install "$UDID" "$APP"
xcrun simctl launch "$UDID" "$ID"
DATA="$(xcrun simctl get_app_container "$UDID" "$ID" data)"
JOURNAL="$DATA/Library/Application Support/Murmur/journal.json"
for i in {1..30}; do test -f "$JOURNAL" && break; sleep 1; done
python3 - "$JOURNAL" <<'PY'
import json,sys
data=json.load(open(sys.argv[1]))
assert data["entries"]==[] and data["vocabulary"]==[], "Fresh app journal not empty"
PY
xcrun simctl terminate "$UDID" "$ID"
UUID=55555555-5555-4555-8555-555555555555
cp "$OUT/synthetic.wav" "$(dirname "$JOURNAL")/$UUID.wav"
python3 - "$JOURNAL" "$OUT/fixture.json" "$UUID" <<'PY'
import time,json,sys
j=json.load(open(sys.argv[1]))
fixture=json.load(open(sys.argv[2]))
j["preferences"]["locale"]="en-US"
j["entries"]=[{"id":sys.argv[3],"created":time.time()-978307200,"duration":fixture["duration"],"locale":"en-US","raw":"","text":"","favourite":False,"status":"saved","note":"Synthetic audio fixture"}]
with open(sys.argv[1],"w") as f: json.dump(j,f)
PY
if xcrun simctl privacy "$UDID" revoke speech-recognition "$ID" > "$OUT/speech-permission.txt" 2>&1; then
  echo "Simulator Apple Speech permission denied; local TinyASR must still work after opt-in" >> "$OUT/speech-permission.txt"
else
  echo "simctl revoke unsupported; UI test rejects any unexpected permission prompt" >> "$OUT/speech-permission.txt"
fi
stage "native-recognition-start"
if xcodebuild -project Murmur.xcodeproj -scheme Murmur -configuration Debug -sdk iphonesimulator -destination "platform=iOS Simulator,id=$UDID" -derivedDataPath "$DERIVED" -parallel-testing-enabled NO -only-testing:MurmurUITests/MurmurSpeechFixtureTests/testSyntheticSavedAudioRecognition -resultBundlePath "$OUT/speech.xcresult" test-without-building > "$OUT/test.log" 2>&1; then
  status=0
else
  status=$?
fi
tail -n 100 "$OUT/test.log"
if test -d "$OUT/speech.xcresult"; then
  xcrun xcresulttool export attachments --path "$OUT/speech.xcresult" --output-path "$OUT/attachments" || echo 'Attachment export unavailable.'
fi
DATA="$(xcrun simctl get_app_container "$UDID" "$ID" data)"
JOURNAL="$DATA/Library/Application Support/Murmur/journal.json"
# Debug synthetic app only: metadata contains locale, assets and formats, no text/audio.
if test -f "$DATA/tmp/murmur-synthetic-format.jsonl"; then
  cp "$DATA/tmp/murmur-synthetic-format.jsonl" "$OUT/format-diagnostic.log"
  cat "$OUT/format-diagnostic.log"
else
  echo "No modern fallback format diagnostic available" > "$OUT/format-diagnostic.log"
fi
stage "native-recognition-returned status=$status"
python3 Smoke/speech_evidence.py result "$JOURNAL" "$OUT/fixture.json" "$UUID" "$status" "$OUT/result.json"
python3 - "$JOURNAL" "$UUID" "$OUT/result.json" <<'PY2'
import json,sys,pathlib
j=json.load(open(sys.argv[1])); e=next(e for e in j['entries'] if e['id'].upper()==sys.argv[2].upper())
r=json.load(open(sys.argv[3]));r['engine']=e.get('recognitionEngine');r['explicitOptIn']=j['preferences'].get('englishTinyASR') is True
pathlib.Path(sys.argv[3]).write_text(json.dumps(r,indent=2));print(json.dumps(r,indent=2));assert r['engine']=='TinyASR English (local)' and r['explicitOptIn']
PY2
stage "native-recognition-verified"
