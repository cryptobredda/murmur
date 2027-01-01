# Build and sign for Google Play

For the tester update, build from `main` with the existing Play application ID `app.murmur.mobile` and upload key. The source version is 0.11.0 (code 12). Confirm that code 12 exceeds every previous Play upload, including drafts, before signing. Keep signing credentials outside Git.

Murmur Trial uses the separate package `app.murmur.mobile.trial` and a development key. It can coexist with the Play app and has its own history, downloads and permissions. Use the release bundle for the Play testing track.

The Gradle release build accepts these environment variables:

```text
MURMUR_UPLOAD_KEYSTORE=/absolute/path/to/your-upload-keystore.jks
MURMUR_UPLOAD_STORE_PASSWORD=<your keystore password>
MURMUR_UPLOAD_KEY_ALIAS=<your upload alias>
MURMUR_UPLOAD_KEY_PASSWORD=<your key password>
```

Set them in protected local tooling/CI secrets; do not commit real values. Then build:

```sh
rustup target add aarch64-linux-android
npm ci --ignore-scripts
npm test
npm run build
node scripts/android-assets.mjs
cd android
./gradlew testDebugUnitTest lintRelease bundleRelease
```

Output: `android/app/build/outputs/bundle/release/app-release.aab`. Without signing variables, Gradle produces an **unsigned review bundle**, which cannot be uploaded to Play as a signed release. The store check script validates copy and pictures, not bundle signing. Verify the final signature, version code, API target, dependency licences and 16 KB native alignment. Test the exact signed artifact through Play's internal track before production.

For this update, select the existing tester tracks in Play Console and review the release notes under `google-play/metadata/en-GB/`. Verify the public privacy URL and relevant Play declarations before rollout. Production publication is a separate decision.

iOS publication is deferred. Apple signing, bundle registration, a native iOS implementation, real iPhone screenshots and App Store privacy labels are not supplied by an Android AAB.
