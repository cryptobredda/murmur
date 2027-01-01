# Changelog

## 0.11.0 — Telegram TinyASR for Android testers

- Try the optional 39 MB English, Russian and Ukrainian pack in onboarding or Models. Parakeet Ultra remains the default. Existing model selections and recordings stay in place.
- Detect the language offline, or choose one explicitly. Accurate mode uses a four-path search and personal vocabulary hints. Fast mode uses greedy decoding.
- Compare TinyASR with other downloaded models on one saved recording. Cancel or retry without deleting the audio.

## 0.10.1 — floating shortcut repair

- Fix the crash when a drag crosses the screen midpoint: keep the microphone and cancel button attached instead of rebuilding their parent during touch dispatch.
- Dock releases to the nearest screen edge, preserve their height and keep expanded controls within the screen while dragging.
- Pause only after a deliberate downward drag released inside the visible pause card. Cancelled gestures cannot resume, pause or turn into taps.
- Add Android device regressions using the production service, views and touch handlers, including repeated side changes and cancellation.

## 0.10.0 — Parakeet Ultra tester update

- Recommend Parakeet Ultra INT8 for new installations, with a pinned 671 MB in-app download and the existing offline CPU/dictionary-guided recognition engine.
- Preserve existing testers' chosen models, downloads, setup, history, audio, personal vocabulary and provider configuration.
- Add Download and use: switch selection only after the new model is verified and loaded. Failed/cancelled downloads retain the previous selection; the original Parakeet remains available for comparison or switching back.
- Add model provenance/licence notices, a reproducible native-model smoke check, upgrade/cancellation tests and a publishing-agent handoff.
- Source version code 10, version 0.10.0. The publishing agent must check the highest Play version code and use the existing application ID/signing identity.

See [ULTRA-UPDATE.md](docs/ULTRA-UPDATE.md). No Play upload or production signing is performed by this source update.

## 0.9.0 — release candidate

- Keep Parakeet as the default; use personal terms during recognition in Accurate mode, with the original decoder when no terms are saved or Fast is selected.
- Preserve more context through short pauses and retry empty wider-search output using the same audio.
- Default English cleanup to British spelling while protecting code, literals and personal terms.
- Learn conservative short phrase corrections and import background corrections without reopening Murmur, acknowledging only successful dictionary writes.
- Add an Accessibility disclosure/consent and publisher/support/privacy links.
- Target Android API 36, update the build tools, migrate predictive back handling and configure optional owner-controlled upload signing.
- Include a Zyralabs store pack: Play copy, privacy/declaration guides, five listing pictures, icons and a feature graphic. iOS branding/copy are drafts; the iOS app is deferred.

Testing APK version: `0.9.0-test`. No production signing credentials or store submission are included. [Accuracy details and validation limits](docs/BRITISH-ENGLISH.md).

## 0.8.0-test — model trials

- Add experimental Nemotron streaming models and optional Piper Alba offline English readback.
- Compare downloaded speech models against the same saved audio; optionally measure against reference text and export results.
- Keep Parakeet selected by default. Experimental models do not establish a general mobile accuracy/speed improvement.

## 0.7.0-test — public review

- Parakeet TDT v3 as the sole local speech model, with verified in-app downloads.
- Optional Qwen3 1.7B writing and default lightweight Smart cleanup.
- Device guidance in onboarding and model settings.
- Compact branded floating control, saved placement, transparency, cancellation, and ten-minute pause.
- Background dictation, automatic insertion, and clipboard fallback with your existing keyboard.
- Saved audio recovery/reprocessing, history, vocabulary/snippets, writing profiles, and optional cloud/sync.
- Public-source packaging, brand imagery, reproducible UI captures, and contributor/privacy/release guides.

This describes the review version, not a production release announcement.
