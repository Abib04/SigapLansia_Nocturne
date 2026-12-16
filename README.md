# SigapLansia

**Your Daily Lifeline for Elder Care** · Team Nocturne · STACK 2026, GDGoC ITB

Case 2: Stronger Communities and Everyday Services.

SigapLansia helps a Caregiver check on an elder at home and a Posyandu cadre
follow up when no check arrives. Puskesmas involvement is simulated in V1.
All examples use synthetic data. The web demo runs in a browser, two
Android entry points run locally and the cloud client is in pilot testing.

| Entry point | What to try |
| --- | --- |
| [Live website](https://sigaplansia.my.id/) · [Web demo](https://sigaplansia.my.id/#demo) | Try a three-question Daily Check in Indonesian or English without signing in. Rotate the phone and switch between the three sample roles. |
| [Stages 1–4 · Firebase emulators](docs/FIREBASE_LOCAL.md) · `app/lib/main_emulator.dart` | Use 18 synthetic seniors to try onboarding, Daily Check, alert follow-up, referrals, offline cards and neighbor invitations. |
| [Original device demo](app/README.md) · `app/lib/main.dart` | Select a synthetic account, submit a Daily Check and reopen seven days of local history. |
| [Four-account Android pilot](docs/VPS.md#four-account-android-pilot) · `app/lib/main_cloud.dart` | The team APK connects to Firebase Auth, Firestore and the [Azure API](https://api.sigaplansia.my.id/healthz). All four test profiles are provisioned. First login, Daily Check on mobile data and push display still need device testing. |

The offline demo, emulator and cloud pilot each have separate data.
Use the 18-senior emulator for resets and manual sweeps. The Azure pilot
has two synthetic seniors, three roles, four test identities and scheduled
WIB jobs. Only the cloud Android build uses remote notifications.

### Cloud client setup

The pilot targets an Ubuntu VPS and Firebase Spark. Follow the
[deployment runbook](docs/VPS.md) for the server, account provisioning,
HTTPS and client builds. Keep direct Firestore access closed. A local
emulator build continues to use the original Functions and rules.

Use an approved test project with a registered Android app
(`com.nocturne.sigaplansia`) and Web app. From `app/`, sign in with
the Firebase CLI and run the following PowerShell commands with the FlutterFire
CLI on your path. The [entry point template](app/tool/main_cloud.dart.template)
and generated options are only needed for cloud builds.

```powershell
$projectId = Read-Host 'Firebase project ID'
flutterfire configure --project=$projectId --platforms=android,web --android-package-name=com.nocturne.sigaplansia --no-apply-gradle-plugins --out=lib/firebase_options.dart
if ($LASTEXITCODE -ne 0) { throw 'FlutterFire setup failed' }
Copy-Item -LiteralPath tool/main_cloud.dart.template -Destination lib/main_cloud.dart
```

Client configuration and the local copy of the entry point stay out of Git.
The cloud client uses FlutterFire options explicitly. For native Android
messaging the cloud Gradle target also reads the generated Android fields.
Keep the emulator's default Firebase app free of native configuration. Run
backend commands from the repository root, where the emulator config lives.

For a test build, first save a fictional number in Firebase Authentication
under Phone and enable the provider. Use the reserved range
`+1 650 555 0100` through `+1 650 555 0199`. From `app/`, supply just the
configured numbers in E.164 format, separated by commas. Never include a
verification code in the build, repository or screenshots.

Supply the deployed HTTPS origin as `SIGAP_API_ORIGIN` and the test list
as `SIGAP_TEST_PHONES` in the [client build commands](docs/VPS.md#build-the-client).

This option restricts the cloud login form to the supplied fictional numbers.
The emulator, the normal cloud build and Kader registration retain Indonesian
phone validation. Firebase still verifies the code. A server profile with the
matching UID, phone and role claim is required to access a dashboard.
The [server](functions/src/vps/server.ts) reuses the TypeScript operations
and runs the WIB schedule in one process. Keep fixture reset and manual
sweep controls confined to the emulator.

### Try Stage 2

Use the [emulator walkthrough](docs/FIREBASE_LOCAL.md). A fresh run starts
with 15 of 18 checks complete. As Dewi, open **Missed-check alerts** and
confirm **Run Demo Sweep**. Expect two P1 alerts and one P2. Run it again
to see zero new alerts. Sign in as Ratna and check Siti Aminah. Return to
Dewi's queue to see the late check alongside the still-open P2 alert.
To test the opposite order, start fresh and record Siti's check before the
sweep. Only the two P1 alerts should appear.

### Try Stage 3

With Siti's alert still open, choose **View alert** and **Acknowledge & Follow Up**
as Dewi. Select **Phone call**, record a factual observation and log an
unreachable attempt. The same Kader still owns the case. Record the next
attempt, choose **Escalate to complaint queue** and supply a category and onset.
The linked report opens immediately. Save a follow-up and record the final
outcome. As Ratna, check **My reports → Resolved** for the timeline.

The [walkthrough](docs/FIREBASE_LOCAL.md) also covers simultaneous claims,
draft recovery, the safe outcome and the emergency panel. Use synthetic
accounts only. Never place a call during a test.

### Try Stage 4

As Dewi, open Siti's pending complaint and save a follow-up. Refer it to
the simulated Puskesmas. As Budi, open Siti's referral, review the seven
days and send a coordination note. Check the reply as Ratna, then return
as Dewi to record the outcome. Only a Kader can close the report.

Ratna can edit the family-reported card and reopen a saved copy offline.
Bima can accept the pending invitation for Lastri to reach three assignments.
See the [walkthrough](docs/FIREBASE_LOCAL.md) for reset controls and the
[UAT worksheet](docs/uat_report.md) for device evidence and participant tasks.

## Review guide

| Question | Evidence |
| --- | --- |
| What works today? | [Android demo and tests](app/README.md) · [Daily development log](docs/DEVELOPMENT_LOG.md) |
| Who can do what? | [Product requirements F1–F8](docs/prd.md) · [Data and access rules](docs/architecture.md) |
| How do screens connect? | [Screen map and UI requirements](docs/design_system.md) |
| How is progress evaluated? | [Delivery stages](docs/agents.md) · [Judging checklist](docs/judging_checklist.md) |

### Three product roles

| Role | Entry and responsibilities in the final design |
| --- | --- |
| Caregiver | A cadre registers the phone number. Family and verified neighbors share one home. Both check and report for linked elders; only family edits family-reported card fields. A neighbor accepts invitations for at most three active elders. |
| Kader / Posyandu (Posyandu Cadre) | Registers elders and Caregivers, links families, verifies and invites neighbors, owns follow-up and closes reports in one service area. |
| Puskesmas (simulated) | Reads only assigned referrals and sends coordination notes. The cadre records the final outcome. |

There is no public sign-up or role picker. Authorized staff provision the initial
cadre and simulated Puskesmas accounts. Each user confirms their own profile and
consent. The four technical claims (`family`, `neighbor`, `cadre`, `nurse_simulated`)
keep permissions distinct. Elders do not need accounts.

## Original device demo · 10 December

This version is a **local-only demo using synthetic data**. It implements demo account
entry, consent acknowledgement, assigned elder lists, three-question Daily Check,
and seven-calendar-day history. It is not a deployed healthcare service.

Implemented:

- Material 3 UI in Bahasa Indonesia and Riverpod state management.
- Eight fixed demo accounts: three family Caregivers, two neighbors, two cadres and one simulated nurse.
- Twenty synthetic elder profiles; each neighbor is assigned two elders.
- Family and neighbor Caregivers can submit checks only for assigned elders; cadres can read
  their assigned area. The nurse view is a clearly marked placeholder with no records.
- Medication, nutrition and condition questions with all answers required.
- One immutable record per elder per Asia/Jakarta calendar day (UTC+7).
- Duplicate-write prevention within the app's repository instance; stale forms are
  rejected after midnight WIB.
- Local serialization through SharedPreferencesAsync, visible save errors and retry.
- Seven-day history shows missing entries explicitly instead of fabricating readings.
- Acknowledgement timestamp is stored locally for demo consent. Signing out clears
  the in-memory session; synthetic records remain on the device for the next demo.

Outside the original device demo:

- Firebase project configuration, phone OTP, custom claims, Firestore and Security Rules.
- Cloud sync, server timestamps, 16:00 missed-check detection, FCM and retry scheduler.
- Cadre action tracking, complaint queue, emergency card, volunteer invitations,
  emergency contact shortcuts, or nurse referral workflow.
- Clinician validation, field interviews and measured user-testing results.

## Run the original device demo locally

Prerequisites: Flutter stable compatible with Dart 3.12.2 or newer, Android SDK,
accepted Android SDK licenses, and an Android emulator or USB-debuggable phone.
The initial code was developed with Flutter 3.44.6. Keep `app/pubspec.lock` under version control for reproducible dependency resolution.

From the repository root:

```powershell
cd app
flutter pub get
flutter devices
flutter run -d <android-device-id>
```

Use `flutter run` without `-d` if only one eligible Android device is available.
No Firebase account, credentials, or network service is required to use the demo
after dependencies have been downloaded.

## Demo walkthrough

1. Select **Rani · Demo**, acknowledge local demo storage, then enter.
2. Open **Siti Aminah → Isi Daily Check**.
3. Answer all three questions and save. The UI explicitly says **Tersimpan lokal**.
4. Open **Riwayat 7 hari** to inspect the recorded answers.
5. The same elder cannot be submitted twice on the same WIB date.
6. Sign out and select **Bu Ratna · Demo** to read that record on the same device.
7. Select **Bima · Demo** to verify that another caregiver's records are not listed.
8. Closing and reopening the app should preserve local demo records; repeat the
   account selection to access them. Actual device persistence still requires a manual check.

The demo clock is the device clock. Production must replace this with authoritative
server-side validation. Cadre views currently show records only; no alert is sent.
One record per calendar day does not imply a maximum 24-hour gap between checks.

## Code structure

```text
app/lib/
  main.dart                      # Original device-only demo
  main_emulator.dart             # Local Firebase app
  main_cloud.dart                # Optional local copy of the cloud entry point
  src/access/                    # Sign-in, consent, directory and role routing
  src/daily/                     # Daily Check, waiting records, history, Kader queue
  src/app.dart                   # Theme and session-based landing screen
  src/domain/care.dart            # Roles, elder/check models, WIB date rules
  src/data/demo_data.dart         # Fixed synthetic accounts and assignments
  src/data/care_repository.dart   # Repository contract and local storage adapter
  src/state/providers.dart       # Session, repository, records and current day
  src/features/                  # Demo entry, home, Daily Check and history
app/test/                        # Business rules and UI workflow tests
functions/src/callables/         # Registration, session and submission checks
functions/src/engines/           # Summary, missed-check detection, retry decisions
functions/src/jobs/              # WIB schedules and the emulator clock
functions/src/triggers/          # Firestore summary updates
functions/test/                  # Unit, access, daily and browser checks
docs/DEVELOPMENT_LOG.md           # Work completed, validation and remaining tasks
```

`CareRepository` separates screens from storage. The current JSON envelope uses
`version`, `consent`, and `checks`. It is a demo format, not the final Firestore schema.
Firebase integration must enforce assignment, consent, date and duplicate rules on
the backend, with dedicated rules for Emergency Card subcollections. Client role
filtering and local preferences are **not a production security boundary**.

Shared preferences are used only for synthetic demo records. They do not provide
the guarantees needed for critical health data. Unreadable local data produces an
error and is not silently erased. The original demo has no cloud backup or cross-device sharing.

## Validation

```powershell
cd app
flutter analyze
flutter test
flutter build apk --debug
```

The initial suite contains 14 tests for WIB rollover, assignment isolation, consent,
serialization/reopening, duplicate submissions, failed writes/retry, corruption,
form completion, history, logout, and narrow-screen enlarged-text layout.
See the development log for actual execution results and build limitations.

This is a non-diagnostic coordination prototype. A completed check does not guarantee
all-day safety. A flagged answer is an operational follow-up hint, not medical triage.
No clinical danger-sign catalog is shipped in this milestone.

## Semifinal to final changelog

| Work date (WIB) | Change since the semifinal design | Evidence and limits |
| --- | --- | --- |
| 10 Dec 2026 | Local Android foundation: consent, linked elders, a Daily Check and seven-day history | [App](app/lib/) · [Tests](app/test/). 20 local elders; no live authentication or sync. |
| 11 Dec 2026 | Defined three roles, cadre registration and referral boundaries | Workflow design milestone, not an app release. |
| 12 Dec 2026 | Reviewed 48 Stitch screens and aligned requirements, access rules and review criteria | [Screen map](docs/design_system.md) · [Change record](docs/DEVELOPMENT_LOG.md). Routing fixes are pending. |
| 13 Dec 2026 | Added English Stage 1 login, role routing, Kader registration, linking and consent | [Local setup](docs/FIREBASE_LOCAL.md) · [Access tests](functions/test/access.integration.cjs) · [Verification](docs/DEVELOPMENT_LOG.md). Device verification remains open. First push [758fc45](https://github.com/Abib04/SigapLansia_Nocturne/commit/758fc454cde47c678bb3b2e1ca20c02de41f7c98). |
| 13 Dec 2026 | Stage 2 Daily Check, sync queue, seven-day history, scheduled detection and Kader demo | [Daily UI](app/lib/src/daily/) · [Integration cases](functions/test/daily.integration.cjs) · [Verification](docs/DEVELOPMENT_LOG.md). Local emulators only. |
| 14 Dec 2026 | Fixed stale Caregiver access, interrupted Daily Checks, slow Kader registration and directory search after cancellation | [Eight regression tests](app/test/session_regression_test.dart) · [Local verification](docs/DEVELOPMENT_LOG.md). Physical phone retest pending. |
| 14 Dec 2026 | Stage 3 Kader ownership, unreachable attempts, three alert outcomes, Caregiver reporting and direct complaint closure | [Case tests](functions/test/cases.integration.cjs) · [Flutter scenarios](app/test/cases_test.dart) · [Log](docs/DEVELOPMENT_LOG.md). Referral actions are scheduled for Stage 4. |
| 14 Dec 2026 | Fixed both Kader emergency shortcuts during a pending save. The open panel now hides personal details when the session loses access. | [Regression tests](app/test/cases_test.dart) · [Local walkthrough](docs/FIREBASE_LOCAL.md) · [Verification](docs/DEVELOPMENT_LOG.md). |
| 15 Dec 2026 | Stage 4 added simulated referrals and replies, offline emergency cards, neighbor verification, invitations, capacity checks and a gated demo reset. | [Flutter scenarios](app/test/stage4_test.dart) · [Emulator tests](functions/test/stage4.integration.cjs) · [Xiaomi run](docs/uat_report.md). Participant trials remain open. |
| 15 Dec 2026 | Added an optional FlutterFire client for Android and Web with isolated offline storage and a separate sign-in screen. | [Setup](#cloud-client-setup) · [Regression tests](app/test/access_test.dart) · [Log](docs/DEVELOPMENT_LOG.md). Cloud sessions remain pending. |
| 15 Dec 2026 | Added a cloud test login for one or more configured fictional phone numbers. | [Setup](#cloud-client-setup) · [Validation tests](app/test/access_test.dart). Provider enabled in the console. End-to-end OTP testing remains open. |
| 15 Dec 2026 | Added a VPS API, protected pilot setup, Android push registration and an in-process WIB scheduler. | [Runbook](docs/VPS.md) · [API integration tests](functions/test/vps.integration.cjs) · [Flutter transport tests](app/test/vps_test.dart). Live server and FCM verification remain open. |
| 16 Dec 2026 | Linked one family test profile to one of two synthetic elders. Enabled HTTPS for the Azure API. | [Deployment checks](docs/DEVELOPMENT_LOG.md) covered live Firebase reads and external HTTPS responses of 200 and 401. Phone login and notification delivery remain open. |
| 16 Dec 2026 | Published the bilingual website, browser demo and family test APK over HTTPS. | Browser checks passed on the [live site](https://sigaplansia.my.id/) at ten widths. All 20 downloaded files matched the build manifest. |
| 16 Dec 2026 | Deployed the [interactive garden](https://sigaplansia.my.id/) with morning, afternoon and night views. | The live site passed Chrome tests at eleven widths. All 24 public files matched the new manifest. [Release record](docs/DEVELOPMENT_LOG.md). |
| 16 Dec 2026 | Configured four synthetic sign-ins, assigned both seniors to the Kader and added notification status, recovery and device cleanup. | [Pilot guide](docs/VPS.md#four-account-android-pilot) · [Flutter tests](app/test/device_push_test.dart) · [API checks](functions/test/vps.integration.cjs). First-use consent and push display still need handset testing. |

At 16:00 WIB, an active elder without a check
generates one alert. A cadre claims it, records contact and an observation,
then closes it as safe, creates a linked complaint or opens emergency support.
A late check leaves the alert open. The local app records ownership, attempts,
the outcome and any linked complaint. Report and assignment changes can
trigger a refresh through per-user Firestore signals. Timed and manual
refresh remain available. The deployed VPS uses revision polling. The
notification gateway passed validation without sending a message. Actual
delivery still requires a registered handset.

**Final demo target:** 18 synthetic elders in Posyandu Melati, Gedongkiwo;
English UI, OTP with authorized test numbers, scoped Firebase access, Android
release and a Web fallback. Emulator accounts are listed in the
[local guide](docs/FIREBASE_LOCAL.md). Add verified release access, the semifinal design
link and deployment links only when ready to share.

The team installed T4-D2 on a Xiaomi M2007J20CG at 20:24 WIB on 15 December,
after the [20:00 target](docs/RUNDOWN.md). Reserve 16–17 December for user
and integration tests, fixes and regression checks. Have the final build ready
by Friday morning, 18 December 2026. Rehearse, verify the links and submit by
18:00 WIB, ahead of the 23:59 WIB cutoff. The 19 December final is pitch and demo only.

The [development log](docs/DEVELOPMENT_LOG.md#evidence-index) links the
four stages to their commits. The [16 December handoff](docs/DEVELOPMENT_LOG.md#pilot-commits)
covers the backend, Android app, automated checks and deployment.

## Known limitations

Use the debug APK with the three USB port forwards in the [setup guide](docs/FIREBASE_LOCAL.md).
The website offers a development-signed Android ARM64 test APK. It uses
the Azure pilot and requires the team's fictional family account. Only use
synthetic data. The emulator build still requires the laptop for test codes
and simulated notifications. The web demo runs without an account.
The offline cache is for synthetic records. It cannot receive remote access
changes while disconnected. The six signs require clinical review before
field use. The [technical checks](docs/uat_report.md) covered one Android phone
and local laptop clients. Participant timing and usability are still unmeasured.
Use the [rehearsal notes](docs/DEMO_SCRIPT.md) to keep the demo and deck aligned.

## Attribution and AI assistance

- Flutter/Dart and Material: application framework and UI components.
- Riverpod: application state and dependency injection.
- shared_preferences: local synthetic demo storage.
- Website: Three.js for 3D objects, Lucide icons and Poppins fonts.
  OpenAI ImageGen created the static family illustration.
- OpenAI Codex: assisted with this local scaffold, code, tests and documentation.
  Codex also assisted with the Stitch review and documentation alignment.
  Team members must review, understand and validate the implementation.
- Earlier proposal disclosures include Google Gemini, Claude AI and Google Stitch
  for research, drafting, design exploration and proposal assets; see the submitted proposal.

No AI/ML model is embedded in the application. Member contributions and real user
validation results must be recorded by the team as work occurs.
