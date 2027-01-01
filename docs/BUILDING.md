# Build Murmur

Murmur bundles a React/TypeScript interface in an Android WebView, with Java services for audio capture, accessibility, the floating control, and local inference. The Android APK is required for local models and cross-app dictation.

## Prerequisites

- Node.js 22+, npm, Git, and JDK 21 (`JAVA_HOME` pointing to your JDK).
- Android SDK platform 36 and Build Tools 36.0.0. Set `ANDROID_HOME` or `ANDROID_SDK_ROOT` to your SDK directory and accept the SDK licences.
- Android NDK **28.2.13676358** and CMake **3.31.6**, installed with SDK Manager.
- Rust stable with Cargo and the ARM64 Android standard library. Run `rustup target add aarch64-linux-android` on the build machine. Tested with Rust 1.101.0.
- Internet for npm, Gradle/Maven dependencies, the pinned native SDK sources, and the checksum-verified Sherpa-ONNX runtime download. Models are downloaded inside the installed app.

Install the SDK using Android Studio's SDK Manager. Machine-specific paths belong in the environment or an untracked `android/local.properties`.

## Build a test APK

```sh
npm ci
npm test
npm run build
node scripts/android-assets.mjs
cd android
./gradlew testDebugUnitTest lintDebug assembleDebug
```

On Windows, use `gradlew.bat`. Gradle 8.11.1 is pinned with a distribution checksum; Android Gradle Plugin 8.9.1 targets API 36. Native dependencies are configured in `android/app/build.gradle`. The pre-build task cross-compiles pinned NeMo-Speech.cpp, GGML and SentencePiece into ARM64 libraries via `scripts/build-nemotron.mjs`. This requires Git and adds time to the first build; later builds are incremental. Sources and generated binaries stay under ignored `android/app/build/nemotron/`. No model weights enter the repository or APK; the small attributed tokenizer vocabulary is bundled.

SDK command-line package names: `platforms;android-36`, `build-tools;36.0.0`, `ndk;28.2.13676358`, `cmake;3.31.6`.

Output: `android/app/build/outputs/apk/debug/app-debug.apk`. The package is `app.murmur.mobile`, currently version `0.11.0-test` (source version code 12, target API 36). Confirm the Play version code is higher than all previous uploads and use the existing [upload identity](../store/SIGNING.md). It targets ARM64 phones; x86 emulators cannot run its native inference libraries.

For a separate test install alongside Play, run `./gradlew -PsideBySide assembleDebug` in `android/`. This debug-only option builds **Murmur Trial** (`app.murmur.mobile.trial`) with independent settings, downloads and history. Only enable one floating service at a time. Release builds always use `app.murmur.mobile`.

## Install

To run native regressions on a connected ARM64 Android device:

```sh
cd android
./gradlew connectedDebugAndroidTest
```

This includes the pure Java tests and `OverlayDragIntegrationTest`. The drag test uses the production service, button views, touch dispatch and WindowManager in an empty debug Activity. Only the window type/token is substituted with an application panel, so it needs no Accessibility permission or personal text fields. It covers 24 alternating side changes, sideways release over the pause area, deliberate pause, release outside the target, cancellation, tapping and expanded controls. The test Activity is excluded from release builds. Device runs are additional to the Linux CI unit tests/lint; they do not establish Samsung-specific behavior or model accuracy.

```sh
adb install -r android/app/build/outputs/apk/debug/app-debug.apk
```

Allow installs from your chosen installer if Android asks. Onboarding downloads models inside Murmur. Grant microphone access and enable the accessibility service to test the floating control.

Debug APKs use the build machine's debug signing key. Different keys cannot update one another. Uninstalling deletes app data, so preserve history and export recordings before uninstalling. Production builds should use a maintainer-owned release key kept outside Git.

## Develop and preview

Run `npm run dev` and use Vite's printed URL. For a production preview, run `npm run build` then `npm run preview`. Browser previews can use configured cloud providers, but cannot run the native models or display the native cross-app overlay. Microphone capture requires a secure context such as localhost or HTTPS.

## Update screenshots

```sh
npx playwright install chromium
npm run docs:capture
```

Set `CHROME_EXECUTABLE` to use an installed Chromium executable. The script captures the real bundled UI with fictional data and a simulated Android bridge, without reading personal history or recordings. See [IMAGERY.md](IMAGERY.md).

Follow [RELEASE.md](RELEASE.md) before distributing an APK. No signing key is included in this repository.

## Prepare a Play bundle and store pack

After copying the frontend assets, run `./gradlew testDebugUnitTest lintDebug lintRelease bundleRelease` from `android/`. Without upload-signing environment variables this produces an **unsigned review AAB**. It cannot be uploaded to Play until built/signed using your upload key. The release variant is non-debuggable. [Signing instructions](../store/SIGNING.md) describe the four optional environment variables and owner-only Console steps.

`npm run store:assets` regenerates the listing copy/pictures from the production frontend and fictional data; `npm run store:check` checks copy limits, image dimensions/size, opaque icons and required documentation. These checks do not validate signing or guarantee store approval. [Store pack](../store/README.md).

## Model UI and native checks

After `npm run build`, run `npx playwright install chromium` followed by `npm run test:ui`. Set `CHROME_EXECUTABLE` to use an installed Chromium instead. This checks downloads, persisted model selection, saved-audio comparison/export, cancellation and wake release, and optional readback using fictional bridge data. It does not execute models or establish phone speed. Real JNI/model smoke-test instructions and physical-device scenarios are in [MOBILE-MODELS.md](MOBILE-MODELS.md).

## Test TinyASR

Gradle runs `scripts/build-tinyasr.mjs` to fetch the pinned runtime sources with a sparse checkout, compile the Rust C API offline and link the ARM64 JNI library with 16 KB page alignment. The app downloads the three gzip files listed under `tinyasr` in `android/app/src/main/assets/native-models.json`. It checks both compressed and extracted sizes and digests. No model files are built into the app.

The optional Linux smoke test uses those three original archives in a local directory, an org.json jar (tested with 20250517), GCC, a JDK and a mono signed 16-bit little-endian PCM recording. After building Android, run from the repository root with absolute paths for your inputs.

```sh
scripts/test-tinyasr-native.sh android/app/build/tinyasr/source "$JSON_JAR" "$PACKS" "$PCM" 16000 en-GB accurate "expected phrase"
```

The test runs the actual unpacker, JNI bridge and recognizer. Repeat with `auto`, `en`, `ru` or `uk`, and with `fast` or `accurate`. A fixed language can begin decoding immediately. Automatic mode detects one language per recording using up to 30 seconds of initial audio, with English as the fallback if detection is inconclusive. Test on a phone with offline mode, the floating control and a saved recording before assessing mobile latency or accuracy.
