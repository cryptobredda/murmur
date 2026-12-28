#!/usr/bin/env bash
# QA only. Actual unmodified product's Reprocess saved audio route on a disposable iOS simulator.
set -Eeuo pipefail
cd "$(dirname "$0")/.."
OUT="$PWD/speech-output"
DERIVED="$PWD/speech-derived"
mkdir -p "$OUT"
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
xcrun simctl boot "$UDID" || xcrun simctl list devices | grep -F "$UDID" | grep -F '(Booted)'
xcrun simctl bootstatus "$UDID" -b
xcrun simctl ui "$UDID" appearance light
# Create audio on the runner from fictional text, never use microphone or user recordings.
say -r 145 -o "$OUT/synthetic.aiff" "The blue notebook has seven pages. Please check the second calendar entry."
afconvert -f WAVE -d LEI16@16000 -c 1 "$OUT/synthetic.aiff" "$OUT/synthetic.wav"
python3 - "$OUT/synthetic.wav" "$OUT/fixture.json" <<'PY'
import wave,sys,struct,hashlib,json
p=sys.argv[1]
with wave.open(p,"rb") as w:
    n=w.getnframes()
    assert w.getnchannels()==1 and w.getframerate()==16000 and w.getsampwidth()==2 and n>32000
    a=struct.unpack("<"+"h"*n,w.readframes(n))
    assert max(map(abs,a))>1000
    out={"duration":n/16000,"frames":n,"sampleRate":16000,"channels":1,"peak":max(map(abs,a)),"sha256":hashlib.sha256(open(p,"rb").read()).hexdigest(),"reference":"The blue notebook has seven pages. Please check the second calendar entry."}
open(sys.argv[2],"w").write(json.dumps(out,indent=2))
print(out)
PY
xcodebuild -project Murmur.xcodeproj -scheme Murmur -configuration Debug -sdk iphonesimulator -destination "platform=iOS Simulator,id=$UDID" -derivedDataPath "$DERIVED" -parallel-testing-enabled NO build-for-testing > "$OUT/build.log" 2>&1 || { tail -n 100 "$OUT/build.log"; exit 1; }
APP="$DERIVED/Build/Products/Debug-iphonesimulator/Murmur.app"
ID="$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$APP/Info.plist")"
[[ "$ID" == "xyz.zyralabs.murmur" ]]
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
python3 - "$JOURNAL" "$OUT/fixture.json" "$UUID" "$OUT/result.json" "$status" <<'PY'
import json,sys,os,hashlib,re
p,fixture,id,out,xcstatus=sys.argv[1:]
j=json.load(open(p));f=json.load(open(fixture));e=next(x for x in j["entries"] if x["id"].upper()==id)
audio=os.path.join(os.path.dirname(p),id+".wav");same=os.path.exists(audio) and hashlib.sha256(open(audio,"rb").read()).hexdigest()==f["sha256"]
ref=re.sub(r"[^a-z0-9 ]","",f["reference"].lower()).split(); hyp=re.sub(r"[^a-z0-9 ]","",e["raw"].lower()).split()
row=list(range(len(hyp)+1))
for i,a in enumerate(ref,1):
    nxt=[i]
    for k,b in enumerate(hyp,1): nxt.append(min(row[k]+1,nxt[k-1]+1,row[k-1]+(a!=b)))
    row=nxt
r={"xcodeExit":int(xcstatus),"status":e["status"],"note":e["note"],"rawActual":e["raw"],"formattedActual":e["text"],"sourceWavUnchanged":same,"wordErrorRate":row[-1]/len(ref)}
open(out,"w").write(json.dumps(r,indent=2));print(r)
assert same,"Original audio was not retained exactly"
if int(xcstatus)==0:
    assert e["status"]=="complete" and e["raw"] and e["text"] and r["wordErrorRate"]<=0.4
PY
exit "$status"
