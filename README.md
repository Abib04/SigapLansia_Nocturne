# SigapLansia

**Your Daily Lifeline for Elder Care** · Team Nocturne · STACK 2026, GDGoC ITB

Case 2: Stronger Communities and Everyday Services.

SigapLansia helps a Caregiver check on an elder at home and a Posyandu cadre
follow up when no check arrives. Puskesmas involvement is simulated in V1.
All examples use synthetic data. The local project has two entry points.

| Entry point | What to try |
| --- | --- |
| [Stages 1–4 · Firebase emulators](docs/FIREBASE_LOCAL.md) · `app/lib/main_emulator.dart` | Use 18 synthetic seniors to try onboarding, Daily Check, alert follow-up, referrals, offline cards and neighbor invitations. |
| [Original device demo](app/README.md) · `app/lib/main.dart` | Select a synthetic account, submit a Daily Check and reopen seven days of local history. |

The two datasets are separate. The emulator synchronizes checks with local
Firestore. SMS, cloud deployment and delivery to physical phone notification
trays are outside this test setup.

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

**Judge 1 follow-up target:** at 16:00 WIB, an active elder without a check
generates one alert. A cadre claims it, records contact and an observation,
then closes it as safe, creates a linked complaint or opens emergency support.
A late check leaves the alert open. The local app records ownership, attempts,
the outcome and any linked complaint. Report and assignment changes can
trigger a refresh through per-user Firestore signals. Timed and manual
refresh remain available. Cloud deployment and push delivery remain open.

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

Record actual work in the [daily evidence log](docs/DEVELOPMENT_LOG.md).
Stage 1 was published on 13 December. After review, push each working day's
changes with their description and actual publication date.

## Known limitations

Use the debug APK with the three USB port forwards in the [setup guide](docs/FIREBASE_LOCAL.md).
The release APK uses development signing. Neither build includes a production
backend. Local test codes and simulated notifications require the laptop.
The offline cache is for synthetic records. It cannot receive remote access
changes while disconnected. The six signs require clinical review before
field use. The [technical checks](docs/uat_report.md) covered one Android phone
and local laptop clients. Participant timing and usability are still unmeasured.
Use the [rehearsal notes](docs/DEMO_SCRIPT.md) to keep the demo and deck aligned.

## Attribution and AI assistance

- Flutter/Dart and Material: application framework and UI components.
- Riverpod: application state and dependency injection.
- shared_preferences: local synthetic demo storage.
- OpenAI Codex: assisted with this local scaffold, code, tests and documentation.
  Codex also assisted with the Stitch review and documentation alignment.
  Team members must review, understand and validate the implementation.
- Earlier proposal disclosures include Google Gemini, Claude AI and Google Stitch
  for research, drafting, design exploration and proposal assets; see the submitted proposal.

No AI/ML model is embedded in the application. Member contributions and real user
validation results must be recorded by the team as work occurs.
