#!/usr/bin/env bash
# Linux host smoke test. Supply the pinned source checkout, an org.json jar, the downloaded gzip files and PCM16LE audio.
set -eu
cd "$(dirname "$0")/.."
source_dir=${1:?path to tinyasr checkout}
json=${2:?path to org.json jar}
shift 2
build=android/app/build/tinyasr/host
mkdir -p "$build/models"
cargo build --offline --manifest-path "$source_dir/Cargo.toml" --target-dir "$build/rust" --release --features c-api
gcc -std=c11 -O2 -shared -fPIC -I"$JAVA_HOME/include" -I"$JAVA_HOME/include/linux" -I"$source_dir/include" \
    android/app/src/main/cpp/tinyasr-jni.c "$build/rust/release/libtinyasr.a" -lm -ldl -pthread -o "$build/libmurmur_tinyasr.so"
javac -cp "$json" -d "$build" tests/native/TinyAsrSmoke.java \
    android/app/src/main/java/app/murmur/mobile/{CancellationCheck,ModelArchive,ModelFiles,ModelIntegrity,RecognitionOptions,TinyAsrAudio,TinyAsrRecognizer}.java
packs=$1
shift
java -Xcheck:jni -Djava.library.path="$build" -cp "$build:$json" app.murmur.mobile.TinyAsrSmoke \
    android/app/src/main/assets/native-models.json "$packs" "$build/models" "$@"
