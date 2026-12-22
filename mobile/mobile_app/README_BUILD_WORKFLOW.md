# ResQ AI — Android Build & Automated Verification Workflow

This document specifies the standard build, automated validation, and device installation workflow for the ResQ AI Flutter mobile client.

---

## 🚀 Quick Start: Single Command Post-Task Workflow

Whenever implementation work is completed on the mobile project, run the single-command post-task orchestrator from PowerShell:

```powershell
cd D:\rapid-response-system\mobile\mobile_app
powershell -ExecutionPolicy Bypass -File scripts\post_task_workflow.ps1
```

### What This Workflow Executes Automatically:
1. **Toolchain Verification**: Confirms Flutter SDK (`flutter`), `apksigner`, and `aapt` are present in Android SDK build-tools.
2. **Dependency Resolution**: Runs `flutter pub get` only if dependencies are missing or stale.
3. **Static Analysis**: Runs `flutter analyze` and halts immediately if any error or warning is detected.
4. **Automated Unit & Reliability Tests**: Executes all mission-critical acceptance tests:
   - `phase6_7_operational_acceptance_test.dart`
   - `phase6_6_automatic_dispatch_test.dart`
   - `phase6_5_landing_page_and_readiness_test.dart`
   - `phase6_0_routing_and_channel_readiness_test.dart`
   - `phase6_4_reliability_and_recovery_test.dart`
5. **Fresh APK Build**: Deletes stale APKs and builds a clean release APK (`flutter build apk --release`).
6. **Artifact Verification & Badging**:
   - Computes SHA-256 fingerprint and file size.
   - Inspects digital signature with `apksigner` to verify signing key.
   - Inspects application ID (`com.example.mobile_app`), `versionCode`, and `versionName` with `aapt`.
   - Generates machine-readable `build_artifacts/build_manifest.json` with Git commit, branch, and test results.
   - Copies artifact to `build_artifacts/resq_ai_release.apk`.
7. **Automated Physical Device Installation**: If an authorized Android phone is connected via ADB, it safely updates the app on the phone without deleting user cache or data.

---

## 🛠️ Script Reference

All scripts reside in `D:\rapid-response-system\mobile\mobile_app\scripts\`.

| Script | Purpose | Common Flags |
|---|---|---|
| `post_task_workflow.ps1` | Master post-task automation orchestrator | `-SkipTests`, `-SkipAnalyze` |
| `build_android.ps1` | Full build & validation pipeline | `-BuildMode release\|debug`, `-AutoInstall`, `-DeviceId <id>` |
| `install_android.ps1` | ADB device detection & APK installation | `-ApkPath <path>`, `-CleanInstall`, `-Launch` |

### Manual Build Examples:
```powershell
# Build release APK with full test suite & static analysis
powershell -ExecutionPolicy Bypass -File scripts\build_android.ps1

# Quick build skipping tests during iterative debugging
powershell -ExecutionPolicy Bypass -File scripts\build_android.ps1 -SkipTests

# Build debug variant and auto-install to connected phone
powershell -ExecutionPolicy Bypass -File scripts\build_android.ps1 -BuildMode debug -AutoInstall
```

### Manual Installation Examples:
```powershell
# Install latest release APK to connected phone (safe update, retains data)
powershell -ExecutionPolicy Bypass -File scripts\install_android.ps1

# Clean re-install (uninstalls old package first to resolve signature conflicts)
powershell -ExecutionPolicy Bypass -File scripts\install_android.ps1 -CleanInstall

# Install and immediately launch the app on phone
powershell -ExecutionPolicy Bypass -File scripts\install_android.ps1 -Launch
```

---

## 📦 Artifact Outputs

Every successful build deposits artifacts into `D:\rapid-response-system\mobile\mobile_app\build_artifacts\`:

- **`resq_ai_release.apk`**: Predictable path to the latest verified release APK.
- **`build_manifest.json`**: Complete audit trail containing:
  - Git commit hash & branch
  - Exact build timestamp (UTC)
  - Validation test outcomes
  - SHA-256 package checksum
  - Signing certificate DN & SHA-256 fingerprint
  - Application ID, Version Name, and Version Code

---

## 🔍 Diagnosing & Resolving Physical Phone Installation Blocks

When installing an Android APK directly on a physical phone, Android enforces several security layers. Below is the exact matrix for diagnosing and clearing blocks:

### 1. Signature Mismatch (`INSTALL_FAILED_UPDATE_INCOMPATIBLE`)
* **Symptom**: Phone screen displays: *"App not installed as package conflicts with an existing package"*, or ADB reports `INSTALL_FAILED_UPDATE_INCOMPATIBLE`.
* **Root Cause**: The phone already has an earlier build installed that was signed with a different debug keystore or machine certificate.
* **Resolution**:
  ```powershell
  # Perform a clean reinstall which safely removes the older conflicting signature
  powershell -ExecutionPolicy Bypass -File scripts\install_android.ps1 -CleanInstall
  ```
  Or manually uninstall the existing "ResQ AI" app from the phone's home screen, then re-run installation.

### 2. Google Play Protect: Enhanced Fraud Protection Block
* **Symptom**: Android displays:
  > *"App blocked to protect your device."*  
  > *"This app can request access to sensitive data. This can increase the risk of identity theft or financial fraud."*  
  > *"The app wasn't installed."*  
  *(The "Install anyway" button is omitted by the OS).*
* **Root Cause**: In select regions (India, Singapore, Thailand, Brazil), Google Play Protect enforces **Enhanced Fraud Protection**. When an APK is sideloaded from internet sources (browsers, messaging apps, file managers) and requests high-risk SMS permissions (`android.permission.SEND_SMS`, `RECEIVE_SMS`, `READ_SMS`), Play Protect automatically aborts package installation to defend against financial fraud / SMS trojans.
* **Legitimate Resolution Options**:
  - **Option A (Recommended for Developers — ADB USB Direct Install)**:
    Google's Enhanced Fraud Protection strictly monitors internet-sideloading sources. It **does NOT** block developer installations via Android Debug Bridge (`adb install`). Simply connect the phone via USB and run:
    ```powershell
    powershell -ExecutionPolicy Bypass -File scripts\install_android.ps1
    ```
  - **Option B (Temporary Play Protect Sideload Override on Handset)**:
    If installing the `.apk` directly from phone storage without a USB cable:
    1. Open **Google Play Store** on the phone.
    2. Tap **Profile icon** (top right) $\rightarrow$ **Play Protect**.
    3. Tap the **Settings gear icon** (top right).
    4. Temporarily toggle **OFF** *"Scan apps with Play Protect"*.
    5. Open the APK file and tap **Install** (it will complete immediately).
    6. **Re-enable** *"Scan apps with Play Protect"* in Play Store settings.
  - **Option C (Production Release Key & Play Protect Appeal/Console)**:
    Sign with a dedicated production keystore (configured in `android/key.properties`) and register the app in the Google Play Console or submit the APK SHA-256 to the [Google Play Protect Developer Appeal Form](https://support.google.com/googleplay/android-developer/contact/protectappeals).

### 3. Android 13/14 "Restricted Settings" (SMS & Background Services)
* **Symptom**: App installs, but offline SMS emergency fallback cannot send messages or runtime SMS permission toggle is greyed out.
* **Root Cause**: Starting in Android 13, Google blocks runtime permissions on sideloaded (non-Play Store) APKs until explicitly authorized.
* **Resolution**:
  1. Open phone **Settings** → **Apps** → **ResQ AI** (or long-press ResQ AI app icon → **App info**).
  2. Tap the **three vertical dots (⋮)** in the top right corner.
  3. Select **"Allow restricted settings"**.
  4. Authenticate (fingerprint / PIN).
  5. Go to **Permissions** → enable **SMS** and **Location**.

### 4. OEM USB Installation Restrictions (Xiaomi / HyperOS / Oppo / Vivo)
* **Symptom**: ADB fails with `INSTALL_FAILED_USER_RESTRICTED` or phone never prompts to install.
* **Root Cause**: OEM Android skins require a SIM card and Mi/Oppo account to allow USB sideloading.
* **Resolution**:
  1. Go to **Settings** → **Developer Options**.
  2. Enable **"USB Debugging"**.
  3. Enable **"Install via USB"** (toggle requires confirming security alerts).
  4. Enable **"USB debugging (Security settings)"**.

### 5. Connecting Phone via ADB
1. Connect phone via USB cable.
2. Select **"File Transfer / Android Auto"** mode (not Charge Only).
3. Confirm RSA fingerprint prompt on phone screen: check **"Always allow from this computer"** → tap **Allow**.
4. Verify ADB connection in PowerShell:
   ```powershell
   adb devices -l
   ```
   Status must show `device` (not `unauthorized` or `offline`).

---

## 🔒 Security & Signing Standards
- **Development Builds**: Development builds use Android's local debug keystore (`~/.android/debug.keystore`). The build script explicitly flags this in `build_manifest.json` as `DEBUG_KEY_SIGNED (Development / Local Test Only)`.
- **Production Releases**: Production keys must be supplied via `android/key.properties` (which is excluded from Git via `.gitignore`). The build scripts never commit secrets or keystores.
