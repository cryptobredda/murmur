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
stage "build-verified"
# Bound boot so runner cancellation cannot be confused with app failure.
stage "boot-start"
python3 - "$UDID" "$OUT/boot.log" <<'PY'
import subprocess, sys
udid, path = sys.argv[1:]
with open(path, "w") as log:
    def run(args, timeout, check=True):
        print("+", " ".join(args), file=log, flush=True)
        return subprocess.run(args, stdout=log, stderr=subprocess.STDOUT,
                              timeout=timeout, check=check)
    try:
        boot = run(["xcrun","simctl","boot",udid], 30, check=False)
        if boot.returncode != 0:
            data = subprocess.check_output(["xcrun","simctl","list","devices","booted","-j"], timeout=20)
            import json
            assert any(d["udid"] == udid for ds in json.loads(data)["devices"].values() for d in ds)
        run(["xcrun","simctl","bootstatus",udid,"-b"], 180)
        run(["xcrun","simctl","ui",udid,"appearance","light"], 30)
    except (subprocess.TimeoutExpired, subprocess.CalledProcessError, AssertionError) as e:
        print("Boot infrastructure failure:", type(e).__name__, file=log, flush=True)
        raise SystemExit(75)
PY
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
if xcrun simctl privacy "$UDID" grant speech-recognition "$ID" > "$OUT/speech-permission.txt" 2>&1; then
  echo "Simulator Speech permission granted" >> "$OUT/speech-permission.txt"
else
  echo "simctl grant unsupported; UI test handles ordinary permission dialog" >> "$OUT/speech-permission.txt"
fi
stage "native-recognition-start"
set +e
xcodebuild -project Murmur.xcodeproj -scheme Murmur -configuration Debug -sdk iphonesimulator -destination "platform=iOS Simulator,id=$UDID" -derivedDataPath "$DERIVED" -parallel-testing-enabled NO -only-testing:MurmurUITests/MurmurSpeechFixtureTests/testSyntheticSavedAudioRecognition -resultBundlePath "$OUT/speech.xcresult" test-without-building > "$OUT/test.log" 2>&1
status=$?
set -e
tail -n 100 "$OUT/test.log"
if test -d "$OUT/speech.xcresult"; then
  xcrun xcresulttool export attachments --path "$OUT/speech.xcresult" --output-path "$OUT/attachments" || echo 'Attachment export unavailable.'
fi
DATA="$(xcrun simctl get_app_container "$UDID" "$ID" data)"
JOURNAL="$DATA/Library/Application Support/Murmur/journal.json"
stage "native-recognition-returned status=$status"
python3 Smoke/speech_evidence.py result "$JOURNAL" "$OUT/fixture.json" "$UUID" "$status" "$OUT/result.json"
stage "native-recognition-verified"
