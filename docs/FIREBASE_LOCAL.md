# Stages 1–4 · Local Firebase walkthrough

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
$env:DEMO_MODE = 'true'
firebase emulators:exec --project demo-sigaplansia --only 'auth,firestore,functions' 'npm --prefix functions run demo'
```

The command starts local Auth, Firestore and Functions, creates synthetic
fixtures, runs the local WIB clock and opens Flutter in Chrome. Leave the terminal open for verification
codes. Press `q` in Flutter to end the demo. The next fresh emulator run starts
with the original fixtures. Dependency installation, the first Firestore binary
download and Firebase Web SDK loading can require internet access.

Use fictional details only. The emulator is isolated on loopback. No cloud
project, private credentials, SMS delivery or VPS is required. A fresh code
appears in the terminal for each request. Avoid sharing console logs.

| Test identity | Phone | First action after consent |
| --- | --- | --- |
| Dewi, Kader | `+628111000003` | Review 18 seniors, including five who live alone. |
| Rina, second Kader | `+628111000005` | Open the same alert as Dewi on a second client. |
| Ratna, family | `+628111000001` | Find Siti Aminah and Hendra among linked seniors. |
| Bima, verified neighbor | `+628111000002` | Review two assignments and a pending invitation for Lastri. |
| Budi, simulated Puskesmas | `+628111000004` | Review Hendra's referral and the simulation badge. |

For a full rehearsal, sign in and confirm **both Dewi and Rina** before
running the sweep. Rina is the assigned recipient for Hasan and Lastri.
The local dispatcher refuses delivery to accounts awaiting consent.
Their alerts still appear in the area queue. If a simulated delivery
already failed for this reason, activate the recipient and reset the
synthetic demo before running a fresh sweep.

1. Use **Test numbers** or type Dewi’s number, request the code and enter it.
   Confirm the profile and privacy notice separately.
2. Choose **Register Caregiver** and **Family**. Use a fictional name,
   `08111000011`, Lastri and a relationship. Confirm that entering the same
   phone again cannot create another account. Use **Link an existing family**
   to connect that account to a different, unlinked senior.
3. Sign out and sign in as `08111000011`. Check the name and consent. Only
   linked seniors should appear. A newly registered neighbor must wait for
   verification and a separate invitation. See Stage 4 below.
4. Verify another, unregistered number. Firebase Auth can create an identity,
   but the server must return account help and withhold all senior data.

## Daily Check and Kader demo

Use a fresh run for each scenario. Leave the original assignments untouched
until you finish the sweep. The separate [device demo](../app/README.md)
still contains its own 20 records.

| Scenario | Steps and expected result |
| --- | --- |
| Baseline | Dewi sees 15 of 18 checked. Siti Aminah, Hasan Basri and Lastri are missing. |
| Demo first | Dewi opens **Missed-check alerts**, taps **Run Demo Sweep** and confirms. Hasan and Lastri appear above Siti. Running again creates zero new alerts. |
| Late report | Ratna opens Siti's **Daily Check**, chooses three answers and saves. With **Has complaint**, the report button opens a prefilled draft. Choose a category and onset before sending. In Dewi's refreshed queue, Siti's P2 alert stays open with the new check. |
| Check first | Restart the emulator with fresh fixtures. Have Ratna check Siti first. The sweep should create two P1 alerts and no P2. |
| Offline retry | Start signed in with a linked, unchecked senior. Temporarily disconnect the client from Functions. Save and look for **Waiting to sync**. Restore connectivity and tap **Retry** or wait for the 20-second retry. The saved check includes its author, WIB time and answers. |
| Repeated check | Open one linked senior on two clients, submit concurrently and inspect the original entry on both. Only one record can exist for that WIB day. |

A signed-in session is required before going offline. Pending checks use
per-user device storage. Assignments and the original date are checked again
when submitting. An expired check is never moved to the new day. Local drafts
and pending data can outlive a server restart. Use fresh browser storage for
a completely independent demo. The dashboard refreshes once per minute and
on resume when idle. An open form retains its selections.

## Stage 3 · Rehearse with two Kaders and a Caregiver

Use two separate client sessions on the same emulator instance. For example,
use the USB debug app for Dewi and Chrome for Rina. Start from **Demo first**
above. Keep the Functions terminal running.

1. **One owner.** Open Siti's alert on both clients. Press **Acknowledge &
   Follow Up** on both. One Kader becomes the owner. The other sees the name
   of the owner and cannot record an outcome. The audit shows WIB timestamps
   and elapsed minutes since detection.
2. **No answer.** As the owner, choose **Phone call** and enter
   “No answer on the first call.” Select **Unable to reach · Log attempt**.
   Check **In follow-up** to see the retained owner. A late Daily Check does
   not finish this work.
3. **Escalation.** Record a second method and observation, for example
   “The family requested a visit.” Choose **Escalate to complaint queue**,
   **Other**, and an onset. **Create linked complaint** opens the new report.
   A failed transaction keeps the alert assigned. Retry the same action.
4. **Direct closure.** In the linked report, enter the follow-up note, log
   a home visit only if the scenario includes one, and press **Save follow-up**.
   Enter a final outcome and press **Resolve report**. Check **Complaint inbox →
   Resolved** and Ratna's **My reports → Resolved**. The direct path displays
   Submitted, Pending review, Follow-up and Resolved. Referral and reply events
   appear only when present. See Stage 4 to try that branch.
5. **Other outcomes.** On a separate alert record a method, notes and
   **Condition safe · Mark resolved**. Verify that no Daily Check appeared.
   On the third alert, **Emergency help** opens a seven-day view from the
   signed-in session. **Emergency help · Record outcome** opens the same
   panel while attempting to save. Only a confirmed write closes the alert.
   While a save is pending, the lower button reads **Emergency help · View only**.
   Both shortcuts still open the panel without sending a second outcome.
   If a session update removes the assignment, the open panel hides the
   personal details, contact buttons and seven-day card. The general dialer
   shortcut remains available. A timeout alone preserves the last loaded card.
   Keep all calls simulated. Stop at the dialer and never place a real call.
6. **Caregiver submission.** As Ratna, choose **Report complaint** on an
   assigned senior, or use **Report Complaint to Cadre** after a Daily Check
   with a complaint. Select the category, indicate onset and optionally add
   notes. Save a draft or send it. If delivery fails, reopen the same form
   and retry unchanged. A persisted submission ID prevents a duplicate.

On active report and alert screens the idle refresh interval is 20 seconds.
Use **Refresh** to request an update immediately. The contact shortcut needs
an active, consenting linked Caregiver. The app also listens for per-user
Firestore refresh signals for report and assignment changes.

## Stage 4 · Referrals, emergency cards and neighbors

Use the workflow fixtures from `run demo` or `run clock`. The smaller
`run seed` fixture intentionally omits the two reports and pending invitation
for regression tests. Restart the suite for a fully fresh run.

1. **Referral.** As Dewi, choose Siti's pending report in **Complaint inbox**.
   Save a follow-up, choose **Refer to Puskesmas Nurse**, enter a factual
   reason of at least ten characters and press **Send referral**. The
   seven dates, reported medication and allergies reflect the time of referral.
2. **Reply.** As Budi, check **SIMULATED V1 WORKFLOW** and **Assigned referrals**.
   Open Siti's case and **Send coordination note**. Budi sees assigned cases
   only. As Ratna check **My reports**. As Dewi, confirm the reply in the
   timeline and record the outcome with **Resolve report**. The reply alone
   leaves the report open. Hendra's preloaded referral is a shortcut for
   practicing Budi's part.
3. **Saved card.** As Ratna, open Siti's **Emergency card** and choose
   **Edit reported information**. Save fictional data and refresh online.
   Leave the account signed in. Disconnect the Android client from the
   emulators, restart the app and open emergency help from the header.
   Check the last sync time, seven dates and offline label. With no saved
   card, the six signs and dialer shortcut must remain available. Stop at
   the dialer. Review the WhatsApp draft without sending it. Check the Maps
   link and address fallback. Kader and neighbor cards are read-only.
   Device storage is for synthetic data only. Revocations require reconnection.
   The Web build needs the app and SDK resources loaded first.
4. **Invitation.** As Bima, check the pending summary, then decline.
   As Dewi, open **Neighbor assignments**, select Bima and invite him to
   Lastri again. Accept as Bima and check **3/3**. A fourth active assignment
   is blocked. Use **Unlink** as Dewi and refresh Bima's account to confirm
   Lastri disappears. For a new neighbor, complete both verification checks
   before inviting. Only seniors living alone with no assigned neighbor
   and no pending invitation are eligible. Changing that living arrangement
   before acceptance blocks the link. Test **Cancel** separately.
5. **Reset.** With `DEMO_MODE=true`, sign in as Dewi or Rina. In **Demo controls**
   select **Reset Synthetic Gedongkiwo Demo State** and confirm. This replaces
   the area's synthetic case and assignment data. Expect 15/18 checks, two
   active reports, Bima at 2/3 and the pending invitation. The reset clears
   this area's simulated deliveries and reminders. Refresh the other
   clients. Auth identities, consent and local drafts persist. Use a clean
   profile for independent runs and avoid a reset with pending submissions.

Use the [UAT worksheet](uat_report.md) to log actual device outcomes.

### Schedule and notification boundaries

The [local clock](../functions/src/jobs/localClock.ts) checks the WIB minute
every ten seconds while the demo is running. For a phone-only demo replace
`run demo` with `run clock` in the startup command. Keep that terminal open.
There is no catch-up when the process is stopped or the computer sleeps.

- At 08:30, eligible Caregivers with pending checks receive a generic local reminder.
- At 16:00, the same [engine](../functions/src/engines/missedCheckEngine.ts)
  used by the demo creates missing alerts. Only a signed-in, active Kader in
  the demo area can run the manual sweep. Set `$env:DEMO_MODE = 'false'`
  before launching to disable manual controls.
- Every five minutes the retry worker checks pending and leased alerts.
  A simulated acceptance writes a generic entry to `demo_notifications`.
  The queue shows delivery state and attempts, including expired notifications.
  Notification expiry leaves the follow-up task open.

These jobs use a local dispatcher. No real FCM messages leave the machine.
The scheduler definitions have not been deployed to Google Cloud. The test
clock and manual trigger do not establish a live 16:00 production run.

## USB device or virtual Android device

Leave the emulators running. For a USB device with debugging enabled, use
a separate terminal. This debug entry point uses localhost on the phone.

```powershell
adb reverse tcp:9099 tcp:9099
adb reverse tcp:8080 tcp:8080
adb reverse tcp:5001 tcp:5001
Set-Location app
flutter devices
flutter run -d <android-device-id> -t lib/main_emulator.dart
```

Replace the placeholder with the detected ID. For an Android virtual device,
skip the three reverse commands and add `--dart-define=ANDROID_AVD=true` to
use `10.0.2.2`. The development HTTP exception is scoped to debug loopback
hosts. Production services and production Android signing are unconfigured.

## Reproduce the checks

Stop the demo before running disposable emulator suites. Each needs a fresh
local dataset and free ports 9099, 8080 and 5001. Run from the repository root.

```powershell
npm --prefix functions run build
npm --prefix functions test
firebase emulators:exec --project demo-sigaplansia --only 'auth,firestore,functions' 'npm --prefix functions run integration'
firebase emulators:exec --project demo-sigaplansia --only 'auth,firestore,functions' 'npm --prefix functions run daily-test'
firebase emulators:exec --project demo-sigaplansia --only 'auth,firestore,functions' 'npm --prefix functions run cases-test'
$env:DEMO_MODE = 'true'
firebase emulators:exec --project demo-sigaplansia --only 'auth,firestore,functions' 'npm --prefix functions run stage4-test'
Set-Location app
flutter build web --release --no-pub --no-web-resources-cdn --no-wasm-dry-run --output=build/browser_test -t test/emulator_browser.dart
Set-Location ..
firebase emulators:exec --project demo-sigaplansia --only 'auth,firestore,functions' 'npm --prefix functions run webtest'
Set-Location app
flutter analyze
flutter test
flutter build web --release --no-pub --no-web-resources-cdn --no-wasm-dry-run --dart-define=SIGAP_BUILD=stage4 -t lib/main_emulator.dart
flutter build apk --debug --target-platform android-arm64 -t lib/main_emulator.dart
flutter build apk --release --target-platform android-arm64 -t lib/main_emulator.dart
```

The [Chrome check](../app/test/emulator_browser.dart) uses a dedicated browser
build, an isolated profile and the local synthetic Auth test API. It exercises
the FlutterFire gateway separately from widget tests. It simulates a failed
submission, reopens the persisted queue and submits to local Firestore. It
then claims and escalates the late alert, resolves the linked report, checks
family visibility and submits a separate Caregiver report. It also exercises
a referral, a Firestore refresh signal, the assigned reply, a saved card,
final closure and invitation acceptance. Set `CHROME_EXECUTABLE`
if Chrome is outside its default Windows location. Never distribute the test
build as the app.

[Callable functions](../functions/src/callables/access.ts) check the server
profile, area, phone, consent and role. [Firestore rules](../firestore.rules)
deny client writes. [Integration tests](../functions/test/access.integration.cjs)
cover direct document access, unknown accounts, consent, conflicts and role
boundaries. [The development log](DEVELOPMENT_LOG.md) records actual outcomes.
