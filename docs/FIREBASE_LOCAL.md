# Stage 1 · Local Firebase walkthrough

Run these commands from the repository root in PowerShell. Use Flutter, Chrome,
Firebase CLI, Node.js with npm, and JDK 21. The Functions runtime target is
Node 22. If Java defaults to an earlier version, select Android Studio's
bundled JDK in this terminal only.

```powershell
$env:JAVA_HOME = 'C:\Program Files\Android\Android Studio\jbr'
$env:Path = "$env:JAVA_HOME\bin;$env:Path"
flutter pub get --directory=app
npm --prefix functions ci
npm --prefix functions run build
```

## Start the demo

```powershell
firebase emulators:exec --project demo-sigaplansia --only 'auth,firestore,functions' 'npm --prefix functions run demo'
```

The command starts local Auth, Firestore and Functions, creates synthetic
fixtures and opens Flutter in Chrome. Leave the terminal open for verification
codes. Press `q` in Flutter to end the demo. The next fresh emulator run starts
with the original fixtures. Dependency installation, the first Firestore binary
download and Firebase Web SDK loading can require internet access.

Use fictional details only. The emulator is isolated on loopback. No cloud
project, private credentials, SMS, WhatsApp or VPS is involved. A fresh code
appears in the terminal for each request. Avoid sharing console logs.

| Test identity | Phone | First action after consent |
| --- | --- | --- |
| Dewi, Kader | `+628111000003` | Review 18 seniors, including five who live alone. |
| Ratna, family | `+628111000001` | Find Siti Aminah and Hendra among linked seniors. |
| Bima, verified neighbor | `+628111000002` | Review two assigned seniors. |
| Budi, simulated Puskesmas | `+628111000004` | Check the simulation badge and empty referral inbox. |

1. Use **Test numbers** or type Dewi’s number, request the code and enter it.
   Confirm the profile and privacy notice separately.
2. Choose **Register Caregiver** and **Family**. Use a fictional name,
   `08111000011`, Lastri and a relationship. Confirm that entering the same
   phone again cannot create another account. Use **Link an existing family**
   to connect that account to a different, unlinked senior.
3. Sign out and sign in as `08111000011`. Check the name and consent. Only
   linked seniors should appear. A newly registered neighbor must wait for
   verification and a separate invitation, planned in slice 5.
4. Verify another, unregistered number. Firebase Auth can create an identity,
   but the server must return account help and withhold all senior data.

The [earlier demo](../app/README.md) still runs from `lib/main.dart` and keeps
its 20 local seniors and Daily Check history separate. The emulator entry
point implements access and registration. Synced Daily Checks, alerts, referrals
and invitation handling are later slices.

## USB device or virtual Android device

Leave the emulators running. For a USB device with debugging enabled, use
a separate terminal. This debug entry point uses localhost on the phone.

```powershell
adb reverse tcp:9099 tcp:9099
adb reverse tcp:5001 tcp:5001
Set-Location app
flutter devices
flutter run -d <android-device-id> -t lib/main_emulator.dart
```

Replace the placeholder with the detected ID. For an Android virtual device,
skip the two reverse commands and add `--dart-define=ANDROID_AVD=true` to
use `10.0.2.2`. The development HTTP exception is scoped to debug loopback
hosts. Production services and production Android signing are unconfigured.

## Reproduce the checks

Stop the demo before running disposable emulator suites. Each needs a fresh
local dataset and free ports 9099, 8080 and 5001. Run from the repository root.

```powershell
npm --prefix functions run build
npm --prefix functions test
firebase emulators:exec --project demo-sigaplansia --only 'auth,firestore,functions' 'npm --prefix functions run integration'
Set-Location app
flutter build web --release --no-pub --no-web-resources-cdn --no-wasm-dry-run --output=build/browser_test -t test/emulator_browser.dart
Set-Location ..
firebase emulators:exec --project demo-sigaplansia --only 'auth,firestore,functions' 'npm --prefix functions run webtest'
Set-Location app
flutter analyze
flutter test
flutter build web --release -t lib/main_emulator.dart
flutter build apk --debug --target-platform android-arm64 -t lib/main_emulator.dart
```

The [Chrome check](../app/test/emulator_browser.dart) uses a dedicated browser
build, an isolated profile and the local synthetic Auth test API. It exercises
the FlutterFire gateway separately from widget tests. Set `CHROME_EXECUTABLE`
if Chrome is outside its default Windows location. Never distribute the test
build as the app.

[Callable functions](../functions/src/callables/access.ts) check the server
profile, area, phone, consent and role. [Firestore rules](../firestore.rules)
deny client writes. [Integration tests](../functions/test/access.integration.cjs)
cover direct document access, unknown accounts, consent, conflicts and role
boundaries. [The development log](DEVELOPMENT_LOG.md) records actual outcomes.
