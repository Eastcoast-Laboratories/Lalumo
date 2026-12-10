---
description: Build and verify Lalumo Android release artifacts, especially targetSdkVersion before Play Store upload
---

# Android Release Verification

Use this skill when preparing or diagnosing a Google Play Android release.

## Verify the artifact, not only the Gradle configuration

Google Play evaluates the uploaded AAB. A warning in Play Console can refer to an older artifact in `download/` or to an older active release track, even when `android/variables.gradle` already contains a newer `targetSdkVersion`.

Inspect the exact AAB before uploading:

```bash
java -jar "$HOME/devtools/bundletool.jar" dump manifest --bundle download/Lalumo_v<version>.aab | sed -n '1,5p'
```

The output must contain the intended values, for example:

```text
android:versionCode="44" android:versionName="7.3"
<uses-sdk android:minSdkVersion="26" android:targetSdkVersion="37"/>
```

## Build artifact location

A release build writes the signed bundle to:

```text
android/app/build/outputs/bundle/release/app-release.aab
```

For upload consistency with older releases, copy it to `download/Lalumo_v<version>.aab` after verifying that the destination does not already exist. Never overwrite a previously uploaded artifact silently.

## Capacitor target SDK support

Capacitor ties each major version to a supported Android target SDK. Capacitor 6 officially targets SDK 34, Capacitor 8 targets SDK 36, and Capacitor 9 targets SDK 37. Treat manually raised SDK values as untested compatibility risk, even when Gradle builds successfully. Do not suppress AGP warnings about unsupported compile SDK versions; upgrade the toolchain or plan the proper Capacitor migration instead.
