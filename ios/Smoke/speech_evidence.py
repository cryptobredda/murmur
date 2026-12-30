"""Validate and record fixture integrity before any iOS simulator work."""
import hashlib
import json
import re
import struct
import sys
import wave
from pathlib import Path

REFERENCE = "The blue notebook has seven pages. Please check the second calendar entry."

def validate_fixture(source):
    source = Path(source)
    with wave.open(str(source), "rb") as wav:
        frames = wav.getnframes()
        if (wav.getnchannels(), wav.getframerate(), wav.getsampwidth()) != (1, 16000, 2):
            raise ValueError("Expected mono 16 kHz PCM16 WAV")
        if not 32000 < frames <= 16000 * 60:
            raise ValueError("Unexpected fixture duration")
        raw = wav.readframes(frames)
        if len(raw) != frames * 2:
            raise ValueError("Truncated fixture samples")
        peak = max(map(abs, struct.unpack("<" + "h" * frames, raw)))
        if peak <= 1000:
            raise ValueError("Silent/inaudible fixture")
    digest = hashlib.sha256(source.read_bytes()).hexdigest()
    return {"duration": frames / 16000, "frames": frames, "sampleRate": 16000,
            "channels": 1, "peak": peak, "sha256": digest, "reference": REFERENCE}

def word_error_rate(reference, actual):
    def tokens(x):
        return re.sub(r"[^a-z0-9 ]", "", x.lower()).split()
    ref, hyp = tokens(reference), tokens(actual)
    if not ref:
        raise ValueError("Empty reference")
    row = list(range(len(hyp) + 1))
    for i, a in enumerate(ref, 1):
        nxt = [i]
        for k, b in enumerate(hyp, 1):
            nxt.append(min(row[k] + 1, nxt[k - 1] + 1, row[k - 1] + (a != b)))
        row = nxt
    return row[-1] / len(ref)

def result(journal_path, fixture_path, entry_id, xcode_exit, out):
    path = Path(journal_path)
    j = json.loads(path.read_text(encoding="utf-8"))
    f = json.loads(Path(fixture_path).read_text(encoding="utf-8"))
    e = next(e for e in j["entries"] if e["id"].upper() == entry_id.upper())
    audio = path.parent / (entry_id + ".wav")
    same = audio.exists() and hashlib.sha256(audio.read_bytes()).hexdigest() == f["sha256"]
    r = {"xcodeExit": int(xcode_exit), "status": e["status"], "note": e["note"],
         "rawActual": e["raw"], "formattedActual": e["text"], "sourceWavUnchanged": same,
         "wordErrorRate": word_error_rate(f["reference"], e["raw"])}
    Path(out).write_text(json.dumps(r, indent=2), encoding="utf-8")
    if not same:
        raise ValueError("Original audio was not retained exactly")
    if int(xcode_exit) != 0 or e["status"] != "complete" or not e["raw"] or not e["text"] or r["wordErrorRate"] > 0.4:
        raise ValueError("Native speech acceptance failed; see result.json")
    return r

if __name__ == "__main__":
    if sys.argv[1] == "fixture":
        value = validate_fixture(sys.argv[2])
        Path(sys.argv[3]).write_text(json.dumps(value, indent=2), encoding="utf-8")
        print("Fixture validated:", value)
    elif sys.argv[1] == "result":
        print(result(*sys.argv[2:]))
    else:
        raise SystemExit("Expected fixture or result")
