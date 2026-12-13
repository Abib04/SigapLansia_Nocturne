# SigapLansia

**Your Daily Lifeline for Elder Care** · Team Nocturne · STACK 2026, GDGoC ITB

Case 2: Stronger Communities and Everyday Services.

SigapLansia helps a Caregiver check on an elder at home and a Posyandu cadre
follow up when no check arrives. Puskesmas involvement is simulated in V1.
All examples use synthetic data. The local project has two entry points.

| Entry point | What to try |
| --- | --- |
| [Stage 1 Firebase emulators](docs/FIREBASE_LOCAL.md) · `app/lib/main_emulator.dart` | Sign in with a local code, confirm personal consent, register seniors and Caregivers as Kader and verify role boundaries across 18 synthetic seniors. |
| [Original device demo](app/README.md) · `app/lib/main.dart` | Select a synthetic account, submit a Daily Check and reopen seven days of local history. |

The two datasets are separate. The Firebase version has no live SMS, cloud
deployment or synced Daily Check yet.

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
  main.dart                      # Flutter entry point and ProviderScope
  src/app.dart                   # Theme and session-based landing screen
  src/domain/care.dart            # Roles, elder/check models, WIB date rules
  src/data/demo_data.dart         # Fixed synthetic accounts and assignments
  src/data/care_repository.dart   # Repository contract and local storage adapter
  src/state/providers.dart       # Session, repository, records and current day
  src/features/                  # Demo entry, home, Daily Check and history
app/test/                        # Business rules and UI workflow tests
docs/DEVELOPMENT_LOG.md           # Work completed, validation and remaining tasks
```

`CareRepository` separates screens from storage. The current JSON envelope uses
`version`, `consent`, and `checks`. It is a demo format, not the final Firestore schema.
Firebase integration must enforce assignment, consent, date and duplicate rules on
the backend, with dedicated rules for Emergency Card subcollections. Client role
filtering and local preferences are **not a production security boundary**.

Shared preferences are used only for synthetic demo records. They do not provide
the guarantees needed for critical health data. Unreadable local data produces an
error and is not silently erased. There is no cloud backup or cross-device sharing.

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
| 13 Dec 2026 | Added English Stage 1 login, role routing, Kader registration, linking and consent | [Local setup](docs/FIREBASE_LOCAL.md) · [Access tests](functions/test/access.integration.cjs) · [Verification](docs/DEVELOPMENT_LOG.md). Device verification remains open. |

**Judge 1 follow-up target:** at 16:00 WIB, an active elder without a check
generates one alert. A cadre claims it, records contact and an observation,
then closes it as safe, creates a linked complaint or opens emergency support.
A late check does not clear the alert. This path is not yet in the local demo.

**Final demo target:** 18 synthetic elders in Posyandu Melati, Gedongkiwo;
English UI, OTP with authorized test numbers, scoped Firebase access, Android
release and a Web fallback. Current local accounts are listed in the
[app guide](app/README.md). Add verified release access, the semifinal design
link and deployment links only when ready to share.

Follow the [team schedule (WIB)](docs/RUNDOWN.md): develop features on 12–15
December, integrate the test build on 16 December and reserve 17–18 December
for testing and submission. Aim to submit by 18:00 WIB on 18 December 2026;
the official cutoff is 23:59 WIB. The 19 December final is pitch and demo only.

Record actual work in the [daily evidence log](docs/DEVELOPMENT_LOG.md).
The first GitHub publication is deferred to the Stage 1 handoff. After review,
push each working day's changes with their description and actual publication date.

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
