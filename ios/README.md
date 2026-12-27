# Murmur for iPhone — first native release candidate

This is a real SwiftUI/AVFoundation/Speech implementation, not a wrapped Android preview. The iPhone workflow is deliberately different because iOS does not supply the Android accessibility overlay or permit microphone access from a custom keyboard.

- Dictate in Murmur, stop, transcribe on-device, edit, explicitly copy or use the system Share Sheet.
- Original PCM WAV and private journal saved before recognition. Failed/cancelled/interrupted recognition can be retried from History; ordinary playback, explicit WAV sharing, favourite/edit/delete, raw text and Apple voice readback.
- Searchable History; local vocabulary and snippet replacement, on-device contextual hints, natural/polished/verbatim and English spoken punctuation.
- Apple Speech only when on-device recognition is supported and available. The request requires on-device recognition. No fallback to server APIs. There is no Murmur account, subscription, analytics or advertising.
- Recordings stop on background/interruption, with audio retained. Long recordings up to 30 minutes are split into consecutive 45-second recognition requests; a word at the boundary may be split. Recognition limits, model availability and accuracy vary by language/device. No claim of Parakeet parity.
- Android-specific overlay/background listening, Parakeet/Qwen model downloads, optional cloud credentials/writing, encrypted WebDAV sync and automatic cross-app correction learning are NOT implemented on iOS. The iOS app does not have a custom keyboard or change other apps' text.

## Build

Use Xcode 26+ and XcodeGen 2.40+ on macOS (the existing Windows PC is upload control, not an iOS compiler).

```sh
swift test --package-path ios/Core
cd ios
xcodegen generate
xcodebuild -project Murmur.xcodeproj -scheme Murmur -configuration Release -sdk iphoneos -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build
```

Open the generated project on a Mac to test on a real iPhone. The project uses the registered iOS bundle ID `xyz.zyralabs.murmur`. Android remains `app.murmur.mobile`. The previously proposed matching iOS identifier was unavailable; this is the first native iPhone release, not an existing iOS migration. Match the intended Apple team and App Store record before signing; no existing Murmur app record was verified. Do not create a duplicate. Select the actual developer team and existing distribution signing assets, confirm minimum OS, version and App Store record. Do not register/alter credentials or upload an unsigned build. A clean compile is not a signed IPA, device test or submission.

## Release acceptance, not yet confirmed
- Actual iPhone: grant microphone/speech, test on-device English, another supported locale, unavailable locale and denied speech/mic. Airplane mode after Apple's speech assets available; verify no network transcription. Record with no credentials, finish, edit/copy to Notes, then play/export original WAV. Verify no microphone capture after leaving app.
- Record and reprocess failure/cancel/interruption, restart app and preserve audio, verify >45s segments and speech spanning boundaries. Test read-aloud, search, favourite, local vocabulary, delete and system share sheet.
- Capture actual iPhone and iPad screenshots if both are submitted, verify accessibility/Dynamic Type and dark appearance, test on a minimum supported physical device; never reuse Android concept images.
- Confirm Apple privacy labels against actual implementation and OS permission behavior. Validate the included privacy manifest/Xcode report. Review [iOS privacy policy](../store/apple/privacy-policy.md) before providing public privacy URL.
- App Store review listing and support route after genuine device validation. No auto-publishing from CI.

## Automated simulator evidence

The standard public macOS CI runner builds the actual native app and runs a disposable
iPhone simulator smoke test. The test first checks an empty fresh journal, then seeds
the explicitly fictional `Smoke/fictional-journal.json` into that simulator only.
It exercises history/search, transcript display, dictionary, settings and local
persistence across restarts, and checks the recovery flag after a simulated
interruption. Screenshots are actual SwiftUI views, not renders or evidence of speech
recognition. The fixture contains no audio or private data; neither microphone nor
on-device recognition is exercised. Actual device microphone, model availability,
speech accuracy, recording retention and App Store signing still need separate
validation. Never seed a journal on an existing user's device.

## Hosted native store build (manual, no automatic upload)

Dedicated Expo project: [@cryptobredda/murmur-ios](https://expo.dev/accounts/cryptobredda/projects/murmur-ios).
Use the official native Xcode builder, not `expo prebuild` or the generic Expo
managed-app build. It generates the XcodeGen project after checkout and pins Xcode
26.6. The separate build configuration is intentionally manual and does not submit
or publish anything. Recheck the free usage/concurrency before invoking it.

Prepare app-specific App Store distribution credentials in the [Murmur Expo credentials
page](https://expo.dev/accounts/cryptobredda/projects/murmur-ios/credentials): a valid
distribution certificate with private key (`.p12`) for the intended Apple team and
an App Store provisioning profile for `xyz.zyralabs.murmur` signed by that
certificate. Do not reuse another app's provisioning profile, disclose credentials,
or create/revoke signing assets without coordination. Apple sign-in and an authorized
App Store Connect record may require the owner's secure intervention.
Official guidance: https://docs.expo.dev/eas/workflows/pre-packaged-jobs/#ios-signing-credentials

Once the actual signing assets and release approvals are confirmed, run from the
clean, verified source checkout using EAS CLI 28.5 or later:
```sh
eas workflow:validate .eas/workflows/murmur-ios-store.yml --non-interactive
eas workflow:run .eas/workflows/murmur-ios-store.yml --non-interactive
```
Verify the resulting signed IPA identity/version and build number before any external
upload. A validated workflow is not a successful build or completed submission.
