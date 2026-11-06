# Android Production Release Pipeline & Play Store Guide

## 1. Application Metadata & Identifiers

| Parameter | Configured Value | Notes |
| :--- | :--- | :--- |
| **Application ID** | `et.aac.ethiopian_aac` | Production bundle ID |
| **App Name** | `አማርኛ AAC` / `Amharic AAC` | Localized Amharic and Default |
| **Version Name** | `1.0.0` | Production release |
| **Version Code** | `1` | Increment sequentially for updates |
| **Compile SDK** | `36` (Android 16 / Baklava) | Clean plugin compilation |
| **Target SDK** | `35` (Android 15) | Exceeds Google Play API 34+ requirement |
| **Min SDK** | `21` (Android 5.0+) | Merged at API 24 by native plugins |

---

## 2. Release Signing Configuration

Debug keys have been **strictly removed** from the release build configuration in `android/app/build.gradle.kts`. When release keys are not present, an unsigned release artifact is generated so debug certificates are never deployed to production.

### Step 1: Generate Production Upload Keystore
Run the following command in terminal (keep this file secure and private):
```bash
keytool -genkey -v -keystore android/app-upload-key.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

### Step 2: Configure `android/key.properties`
Copy `android/key.properties.example` to `android/key.properties`:
```properties
storePassword=YOUR_STORE_PASSWORD
keyPassword=YOUR_KEY_PASSWORD
keyAlias=upload
storeFile=app-upload-key.jks
```
*(Alternatively, supply environment variables `ANDROID_KEYSTORE_PATH`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD` in CI/CD).*

> **Security Note**: `android/key.properties`, `*.jks`, and `*.keystore` are protected in `.gitignore` and must never be committed to Git.

---

## 3. Production Build Commands

Once `key.properties` is configured:

```bash
# Clean and verify dependencies
flutter clean
flutter pub get
flutter analyze
flutter test

# Build production App Bundle for Google Play Store upload
flutter build appbundle --release

# Build standalone APK (for sideloading / testing)
flutter build apk --release
```

- **Production AAB Artifact**: `build/app/outputs/bundle/release/app-release.aab`
- **Production APK Artifact**: `build/app/outputs/flutter-apk/app-release.apk`

---

## 4. Google Play Store Data Safety Disclosures

The application is built offline-first with zero internet connectivity permissions. Use the following answers when completing the Play Console Data Safety questionnaire:

| Questionnaire Question | Response | Justification |
| :--- | :--- | :--- |
| **Does the app collect or share user data?** | **No** | Zero cloud servers, zero analytics, zero external API requests. |
| **Is data transferred over the internet?** | **No** | App manifest does not request `android.permission.INTERNET`. |
| **Audio Data** | **Not Collected** | The `RECORD_AUDIO` permission is used solely on-device when a caregiver/user records voice for a custom vocabulary item. Audio files are saved locally on the device file system and never transmitted. |
| **Photos and Videos** | **Not Collected** | Image picking is used exclusively on-device to assign pictures to custom vocabulary items. Files are stored locally and never uploaded. |
| **User Identifiers / Device IDs** | **None** | No user accounts, advertising IDs, or analytics SDKs exist. |
| **Target Audience** | **Accessibility / All Ages** | Communication tool suitable for children and adults with speech/language impairments. |

---

## 5. Native Dependencies & Proguard / R8 Verification

Keep rules in `android/app/proguard-rules.pro` ensure proper minification and symbol retention:
- **`com.tekartik.sqflite.**`: Native SQLite database engine preserved.
- **`xyz.luan.audioplayers.**`: MediaPlayer platform channel bindings preserved.
- **`com.llfbandit.record.**`: Native microphone recorder bindings preserved.
- **`android.speech.tts.**`: Native TextToSpeech engine and utterance listener callbacks preserved.
- **`com.google.android.play.core.**`: Unused deferred components suppressed (`-dontwarn`).

