# Android closed-test reviewer evidence checklist (0.10.1 / code 11)

Existing Play internal artifact: app.murmur.mobile 0.10.1, versionCode 11, target API 36, upload certificate SHA-256 319AD523A9D4678E075E56253ACBD4D4493A7655DC5792AB96EAD08AED043EB0. Source commit 7784a0ffb239af865b4a76b7ea25a6c81c110e9f. The release artifact has already been uploaded to internal testing; reuse the existing version code in closed testing, not a second upload. Historical local QA (39 tests and 16 KB library checks) is not a fresh reviewer video. The signed artifact is not changed by this documentation.

## Record on a physical test phone using a harmless local editable text field

1. Open actual installed Murmur build; show About/version, then onboarding and speech model download (Parakeet Ultra recommended) or already installed verified local model. No account/API credentials needed.
2. Start/stop an in-app recording using a short fictional phrase such as “Murmur review, sample note”. Show History, saved audio and playback.
3. Open Murmur accessibility setup. Show the complete native disclosure and both choices. Choose Not now to verify app dictation still works; then reopen, choose Agree and continue, enable Murmur in Android Accessibility Settings as instructed. Do not enable other apps or read real private messages.
4. Open a synthetic editable field, show the idle floating logo and no active microphone. Tap to record, show the active-session Android notification with stop/cancel, tap Finish, show inserted output or clipboard fallback. The short processing service may display the processing notification; audio stays available in History if cancelled/timed out. Do not claim insertion into protected editors.
5. Move the floating shortcut left/right, release over a safe position, show it docks and keeps height. Downward drag over visible Pause target is needed to pause for 10 minutes; show non-pause drag and Resume. Show correction learning toggle and demonstrate disabling it.
6. Focus a synthetic password field, confirm no control or capture; then disable the accessibility service to show it remains user-controlled. Revoke test permissions if requested.

Existing code declares `isAccessibilityTool=false`. Optional user-enabled service locates editable fields, reads relevant app/cursor/draft context to insert dictation, and optionally observes edits in the same field for up to two minutes after recent insertion to derive short local corrections. Password fields and identified unrelated changes are excluded. No autonomous actions, automatic message submission or always-on capture. Local mode requires one model download; cloud processing/sync only when explicitly configured. Review actual Data safety worksheet against current listing.

Foreground service declares microphone plus shortService for active user-triggered background dictation; capture is user started, stop or cancel immediately, and Android displays the active-session notification. Processing switches to bounded short-service mode on supported OS; saved audio can be retried. Do not assert that a static screen proves this. Refer to actual recording and source.

Official policy: https://support.google.com/googleplay/android-developer/answer/10964491 and https://support.google.com/googleplay/android-developer/answer/13392821.

**Status:** this is a reviewer capture checklist and source-grounded declaration draft. No new physical-device recording, Play declarations, track promotion, tester invitations or production rollout have been performed. Device access and an authentic demonstration are still required. No fabricated video.
