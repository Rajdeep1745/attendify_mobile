# Attendify commands

Run these commands from the `attendify_mobile` project directory on Windows. Use the **Git Bash** blocks in Git Bash and the **PowerShell** blocks in PowerShell. The [README](../README.md) describes the app and its setup; this page holds the commands.

## Prepare a new checkout

Start the sibling API and database first. Copy `.env.example` and edit `API_BASE_URL` to an HTTP or HTTPS address that the device can reach. Include `/api` and omit a trailing slash. The `.env` file is bundled in the APK, so rebuild after changing it.

```bash
flutter pub get
```


## Run the app

Connect a phone with USB debugging enabled or start an Android emulator. These commands are the same in Git Bash and PowerShell:

```text
flutter run
```

If more than one device appears, use `flutter run -d <device-id>` with the ID shown by `flutter devices`.

## Build a debug APK

Debug APKs use Android's debug signing key and do not require the production keystore. Run the same command in Git Bash or PowerShell:

```text
flutter build apk --debug
```

The output is `build/app/outputs/flutter-apk/app-debug.apk`. A debug signed APK cannot update an installed production APK; use it for development only.

## Configure release signing once per computer

Get the **existing** Attendify release keystore and alias from the release owner through a private channel. The keystore used for the website's existing APK must be reused so users can update without uninstalling. Keep at least two encrypted backups in separate places. Do not commit the keystore or passwords.

Copy the template and open it for editing:

**Git Bash**

```bash
if [ ! -f android/key.properties ]; then cp android/key.properties.example android/key.properties; fi
notepad.exe android/key.properties
mkdir -p "$HOME/.gradle"
notepad.exe "$(cygpath -w "$HOME/.gradle/gradle.properties")"
```

**PowerShell**

```powershell
if (-not (Test-Path android/key.properties)) { Copy-Item android/key.properties.example android/key.properties }
notepad android/key.properties
New-Item -ItemType Directory -Force "$HOME/.gradle" | Out-Null
notepad "$HOME/.gradle/gradle.properties"
```

In `android/key.properties`, set `storeFile` to the keystore path relative to `android/` (or an absolute local path), and fill in `storePassword`, `keyAlias`, and `keyPassword`. In the private Gradle properties file opened above, add:

```properties
ATTENDIFY_APPLICATION_ID=com.attendify.mobile
```

These private files are ignored by Git. CI can instead supply `ATTENDIFY_STORE_FILE`, `ATTENDIFY_STORE_PASSWORD`, `ATTENDIFY_KEY_ALIAS`, `ATTENDIFY_KEY_PASSWORD`, and `ORG_GRADLE_PROJECT_ATTENDIFY_APPLICATION_ID` as secret environment variables. Never generate a new key for routine updates.

## Build the first 1.0.0+1 release

The website already contains a signed `1.0.0+1` APK. If you want to rebuild the current app as your first official `1.0.0+1` release, explicitly allow that one-time same-version build:

**Git Bash**

```bash
./scripts/build-release.sh -Version 1.0.0 -BuildNumber 1 -InitialRelease
```

**PowerShell**

```powershell
.\scripts\build-release.ps1 -Version 1.0.0 -BuildNumber 1 -InitialRelease
```

This still checks the existing APK's application ID and signing certificate. It writes `build/releases/Attendify-1.0.0+1.apk`; the website folder is unchanged unless you add `-CopyToWebsite`. If anyone installed the existing `1.0.0+1` APK, this rebuild has the **same version code** and should not be treated as a version increase. For the next distributed update, use `1.0.1+2` or a higher build number.

## Build a signed update APK

Choose a version and build number higher than the latest APK distributed to users. The examples below produce `1.0.1+2`; change both numbers for later releases. The script updates `pubspec.yaml`, compares against the last distributed APK, builds, and verifies the new APK's ID, version, and signing certificate.

**Git Bash**

```bash
./scripts/build-release.sh -Version 1.0.1 -BuildNumber 2
```

**PowerShell**

```powershell
.\scripts\build-release.ps1 -Version 1.0.1 -BuildNumber 2
```

The scripts use the highest-build versioned APK in `../attendance-app-cu/public/apk/` as the previous distributed APK by default, falling back to the legacy `Attendify.apk`. If that website checkout is not beside this project, supply the latest distributed APK explicitly:

**Git Bash**

```bash
./scripts/build-release.sh -Version 1.0.1 -BuildNumber 2 -PreviousApk 'C:\Users\Dell\Desktop\Projects\attendance-app-cu\public\apk\Attendify.apk'
```

**PowerShell**

```powershell
.\scripts\build-release.ps1 -Version 1.0.1 -BuildNumber 2 -PreviousApk 'C:\Users\Dell\Desktop\Projects\attendance-app-cu\public\apk\Attendify.apk'
```

The result is `build/releases/Attendify-<version>+<build>.apk`. The script rejects a missing prior APK, a non-increasing build number, a changed application ID, or a changed signing certificate. Review the output and commit the `pubspec.yaml` version change with the release. Add `-CopyToWebsite` when you want the verified APK copied into the sibling website's `public/apk` folder as part of this build.

## Check and publish the APK

Run the existing checks before distribution in either shell:

```text
flutter analyze --no-pub
flutter test --no-pub
```

Inspect any failures before publishing. The release script already verifies the built APK's signature, package, and version and prints the signing certificate SHA-256. The existing distribution certificate is `9548c3684f23e8e37a0f61b22de4011d1e7b94699bf44bcea2ddf89ce156d647`, and its release application ID is `com.attendify.mobile`.

Once ready to make the APK available through the website, use `-CopyToWebsite` with the release command. It builds, verifies, and copies the versioned APK without replacing the legacy `Attendify.apk`. These examples build and copy the first `1.0.0+1` release:

**Git Bash**

```bash
./scripts/build-release.sh -Version 1.0.0 -BuildNumber 1 -InitialRelease -CopyToWebsite
```

**PowerShell**

```powershell
.\scripts\build-release.ps1 -Version 1.0.0 -BuildNumber 1 -InitialRelease -CopyToWebsite
```

For later releases, use a higher version and build number and omit `-InitialRelease`. The script refuses to overwrite a different APK with the same versioned filename. If the website checkout is elsewhere, pass `-WebsiteApkDirectory` with its existing `public/apk` folder.

For example, to build and copy the next update:

**Git Bash**

```bash
./scripts/build-release.sh -Version 1.0.1 -BuildNumber 2 -CopyToWebsite
```

**PowerShell**

```powershell
.\scripts\build-release.ps1 -Version 1.0.1 -BuildNumber 2 -CopyToWebsite
```

To copy an APK that you already built without rebuilding, use the manual command below. Update its filename to match the version you built:

**Git Bash**

```bash
cp './build/releases/Attendify-1.0.0+1.apk' '../attendance-app-cu/public/apk/Attendify-1.0.0+1.apk'
```

**PowerShell**

```powershell
Copy-Item '.\build\releases\Attendify-1.0.0+1.apk' '..\attendance-app-cu\public\apk\Attendify-1.0.0+1.apk'
```

Keep a copy of the distributed APK as the reference for the next release. Copying into `public/apk` makes the file available to the website backend; deployment still requires the website and backend to use that folder.

## Update an installed app

Users open the new APK and approve Android's update prompt. On a connected test device, an authorized developer can install over the existing app with:

```text
adb install -r build/releases/Attendify-1.0.0+1.apk
```

Do not uninstall the app for a normal update. Android retains local data when the application ID and certificate match and the version code increases. An invalid server token may still require a new login after the update.

`INSTALL_FAILED_VERSION_DOWNGRADE` means the build number is too low. `INSTALL_FAILED_UPDATE_INCOMPATIBLE` usually means a different signing certificate; recover the original keystore and rebuild. If that keystore is irretrievably lost, existing installations cannot accept a direct APK update. HTTP API URLs are supported, but HTTP sends authentication traffic without transport encryption.
