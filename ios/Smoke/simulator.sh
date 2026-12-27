#!/usr/bin/env bash
# Only this disposable, dedicated GitHub-hosted iOS simulator; never a real user device.
set -Eeuo pipefail
cd "$(dirname "$0")/.."
OUT="$PWD/smoke-output"
DERIVED="$PWD/smoke-derived"
mkdir -p "$OUT"
xcrun simctl list devices available -j > "$OUT/available-devices.json"
read -r UDID MODEL_RUNTIME < <(python3 - "$OUT/available-devices.json" <<'PY'
import json,sys
data=json.load(open(sys.argv[1]))
priority=["iPhone 17 Pro Max","iPhone 16 Pro Max","iPhone 16 Plus","iPhone 15 Pro Max","iPhone 15 Plus"]
for runtime,devices in sorted(data["devices"].items(),key=lambda pair:tuple(map(int,pair[0].split("iOS-")[-1].split("-"))) if "iOS-" in pair[0] else (),reverse=True):
    if "iOS-26-" not in runtime: continue
    for model in priority:
        for d in devices:
            if d["name"] == model and d.get("isAvailable",False):
                print(d["udid"],model+" / "+runtime)
                sys.exit(0)
sys.exit("No compatible large-screen iOS 26 simulator on this runner")
PY
)
echo "Selected $UDID: $MODEL_RUNTIME"
xcrun simctl boot "$UDID" || xcrun simctl list devices | grep -F "$UDID" | grep -F '(Booted)'
xcrun simctl bootstatus "$UDID" -b
xcrun simctl ui "$UDID" appearance light
xcrun simctl status_bar "$UDID" override --time "9:41" --dataNetwork wifi --wifiMode active --wifiBars 3 --batteryState discharging --batteryLevel 100 || echo "Optional status bar override unavailable; continue authentic runtime QA."
xcodebuild -project Murmur.xcodeproj -scheme Murmur -configuration Debug -sdk iphonesimulator -destination "platform=iOS Simulator,id=$UDID" -derivedDataPath "$DERIVED" -parallel-testing-enabled NO build-for-testing > "$OUT/simulator-build.log" 2>&1 || { tail -n 100 "$OUT/simulator-build.log"; exit 1; }
APP="$DERIVED/Build/Products/Debug-iphonesimulator/Murmur.app"
test -d "$APP"
BUNDLE_ID="$(/usr/libexec/PlistBuddy -c "Print CFBundleIdentifier" "$APP/Info.plist")"
[[ "$BUNDLE_ID" == "xyz.zyralabs.murmur" ]]
xcrun simctl install "$UDID" "$APP"
xcrun simctl launch "$UDID" "$BUNDLE_ID"
DATA="$(xcrun simctl get_app_container "$UDID" "$BUNDLE_ID" data)"
JOURNAL="$DATA/Library/Application Support/Murmur/journal.json"
for i in {1..30}; do test -f "$JOURNAL" && break; sleep 1; done
python3 - "$JOURNAL" <<'PY'
import json,sys
data=json.load(open(sys.argv[1]))
assert data["entries"] == [] and data["vocabulary"] == [], "Fresh app journal not empty"
print("Fresh simulator startup wrote an empty private journal.")
PY
sleep 2
xcrun simctl io "$UDID" screenshot "$OUT/00-fresh-dictate.png"
xcrun simctl terminate "$UDID" "$BUNDLE_ID"
# Seed fictional local journal text ONLY. This explicitly does not exercise speech.
cp Smoke/fictional-journal.json "$JOURNAL"
set +e
xcodebuild -project Murmur.xcodeproj -scheme Murmur -configuration Debug -sdk iphonesimulator -destination "platform=iOS Simulator,id=$UDID" -derivedDataPath "$DERIVED" -parallel-testing-enabled NO -resultBundlePath "$OUT/smoke.xcresult" test-without-building > "$OUT/simulator-test.log" 2>&1
status=$?
set -e
tail -n 100 "$OUT/simulator-test.log"
if test -d "$OUT/smoke.xcresult"; then
  xcrun xcresulttool export attachments --path "$OUT/smoke.xcresult" --output-path "$OUT/attachments" || echo 'Attachment export failed; xcresult retained.'
fi
# Capture only a narrow factual state summary from the disposable synthetic
# journal even on test failure, so a UI assertion can be compared to disk.
DATA="$(xcrun simctl get_app_container "$UDID" "$BUNDLE_ID" data)"
JOURNAL="$DATA/Library/Application Support/Murmur/journal.json"
python3 - "$JOURNAL" "$OUT/final-journal-state.json" <<'PY'
import json,sys
data=json.load(open(sys.argv[1]))
entries={x["id"]:x for x in data["entries"]}
summary={"removeFillers":data["preferences"]["removeFillers"],
         "interruptedFixtureStatus":entries["33333333-3333-4333-8333-333333333333"]["status"],
         "originalTranscriptPreserved":entries["11111111-1111-4111-8111-111111111111"]["text"].startswith("Prepare the release notes")}
with open(sys.argv[2],"w") as f: json.dump(summary,f,indent=2)
print("Synthetic journal final state:",summary)
PY
if ((status != 0)); then exit "$status"; fi
python3 - "$JOURNAL" <<'PY'
import json,sys
data=json.load(open(sys.argv[1]))
e={x["id"]:x for x in data["entries"]}
assert e["33333333-3333-4333-8333-333333333333"]["status"] == "saved"
assert e["11111111-1111-4111-8111-111111111111"]["text"].startswith("Prepare the release notes")
assert data["preferences"]["removeFillers"] is True
print("Fixture journal interruption recovery, transcript preservation and settings persistence verified.")
PY
echo "Runtime smoke validated navigation and local persistence, NOT microphone/speech or a physical device."
