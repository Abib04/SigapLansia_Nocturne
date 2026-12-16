# Development log · SigapLansia

Team Nocturne · STACK 2026 · Dates use Asia/Jakarta (WIB).
[Project overview](../README.md) · [Product requirements](prd.md) · [Delivery rules](agents.md) · [Judging evidence](judging_checklist.md)

## Evidence index

| Work date | Deliverable | What a reviewer can inspect | Publication evidence |
| --- | --- | --- | --- |
| 10 Dec 2026 | Local Android baseline | [Demo setup](../app/README.md), [repository](../app/lib/src/data/care_repository.dart), [tests](../app/test/) | Local work; no same-day commit recorded. |
| 11 Dec 2026 | Product decisions and 15-page workflow | F1, F6 and F7 in the [PRD](prd.md); source: team workflow PDF dated 11 Dec | Design work; no same-day commit recorded. |
| 12 Dec 2026 | Stitch review and documentation alignment | [Screen map](design_system.md), [authorization contract](architecture.md), [review checklist](judging_checklist.md) | Local only. The team deferred the first commit and push to the Stage 1 handoff. |
| 13 Dec 2026 | Stage 1 continuation · F1, F7 | [Emulator setup](FIREBASE_LOCAL.md), [Flutter access](../app/lib/src/access/), [Functions tests](../functions/test/) | Published 13 Dec WIB on main · [758fc45](https://github.com/Abib04/SigapLansia_Nocturne/commit/758fc454cde47c678bb3b2e1ca20c02de41f7c98) |
| 13 Dec 2026 | Stage 2 · F2, F3A, F8 | [Daily module](../app/lib/src/daily/), [emulator checks](../functions/test/daily.integration.cjs) | Committed 14 Dec · [7bdb812](https://github.com/Abib04/SigapLansia_Nocturne/commit/7bdb81265dc0dcb4f362314c5cc8548ccdeaa005) |
| 14 Dec 2026 | Stage 1–2 fixes · F1, F2, F7 | [Flutter regression cases](../app/test/session_regression_test.dart) | Android transport [0776b7a](https://github.com/Abib04/SigapLansia_Nocturne/commit/0776b7a95f22d45e626fe28d1ba8ee4476b6e352) · regression tests [7bdb812](https://github.com/Abib04/SigapLansia_Nocturne/commit/7bdb81265dc0dcb4f362314c5cc8548ccdeaa005) |
| 14 Dec 2026 | Stage 3 · F3 and direct F4 workflow | [Rehearsal guide](FIREBASE_LOCAL.md) · [Case integration suite](../functions/test/cases.integration.cjs) | Follow-up [b7e8a87](https://github.com/Abib04/SigapLansia_Nocturne/commit/b7e8a87a061702323d1386890d6f2c4ce27b1383) · emergency access [19af050](https://github.com/Abib04/SigapLansia_Nocturne/commit/19af0503f248e9421028221d20c5a1ce5360f068) |
| 15 Dec 2026 | Stage 4 · F4–F6, F8 | [Xiaomi results](uat_report.md) · [Demo rehearsal](DEMO_SCRIPT.md) | Role handoffs [03c1c69](https://github.com/Abib04/SigapLansia_Nocturne/commit/03c1c694904fd67325a47011f14df8e7416bdb13) · verification [e20c928](https://github.com/Abib04/SigapLansia_Nocturne/commit/e20c928659003e7868c1b458264670b693229911) |
| 15–16 Dec 2026 | Azure API and four-account Android pilot | [Pilot setup](VPS.md) · [Test cases](../functions/test/vps.integration.cjs) | [16 Dec commits](#pilot-commits) |
| 16 Dec 2026 | Website and family APK | [Live demo](https://sigaplansia.my.id/#demo) | Hosted on Azure. Website source is outside this app release. |

The first local Git inspection on 12 December found no commits on `main`.
These work dates explain the baseline; they do not assert retrospective Git
activity. A local commit alone is not proof that a push succeeded.

## 10 December 2026 — Stage 1 local foundation

### Scope and authorization

At the close of 10 December the work was local to `SigapLansia_Nocturne`. No commit or push had been performed.
The team requested a local demo first because no Firebase project had been configured.
Consequently, this milestone delivers demo account access and local persistence;
the original phase's real OTP/backend targets remain pending.

### Changes

1. Created the Android Flutter project in `app`, package `com.nocturne.sigaplansia`.
2. Added Riverpod and shared_preferences, with a dependency lockfile.
3. Replaced the counter template with a Bahasa Indonesia Material 3 interface.
4. Added fixed demo account selection and explicit consent acknowledgement.
5. Seeded 20 synthetic elders, 3 family Caregivers, 2 neighbor Caregivers, 2 cadres and 1 simulated nurse.
6. Implemented assigned elder lists and read-only cadre views; nurse referrals are
   clearly identified as not available yet.
7. Implemented three required Daily Check questions, local saving, save errors,
   duplicate prevention, day rollover handling, and a seven-day record history.
8. Separated domain rules, storage adapter, repository, state and screens.
9. Added repository and widget tests; no field-test results are claimed.
10. Added setup/demo instructions, known limitations, attribution and AI disclosure.

### Verification

- `flutter test --no-pub`: **14 tests passed**.
- Test coverage includes: consent enforcement, assignment isolation, role spoofing,
  volunteer seed limits, WIB midnight, reopening serialized records, concurrent
  duplicate rejection, stale forms, failed-write retry, corrupt-data preservation,
  phone-sized UI workflow, logout and enlarged-text layout.
- `dart analyze`: **No issues found**.
- `flutter build apk --debug --no-pub`: attempted, then interrupted after several
  minutes without completion. The Gradle thread inspection showed a network read.
- Offline diagnostic `gradlew.bat assembleDebug --offline --console=plain`: failed
  during plugin resolution because `kotlin-gradle-plugin-2.2.20-gradle813.jar`
  (`org.jetbrains.kotlin:kotlin-gradle-plugin:2.2.20`) was not cached at that time. APK compilation
  is **not verified**; rerun the online build when dependency downloads complete.
  No dependency versions were downgraded and no SDK installations were changed.
- Actual phone/emulator interaction and durable restart persistence have not yet
  been manually verified. Widget tests use an injected in-memory storage adapter.

### Stage 1 closeout — 10 December

This was a local-demo milestone, not completion of integrated slices 0–2.
Firebase, target UI and device verification were carried forward.

During a later build attempt, the Kotlin 2.2.20 dependency was downloaded and its
checksum verified. More Android dependencies began downloading, but the user
requested that the build be stopped. No APK or phone installation was verified.

## 11 December 2026 — Workflow decisions (F1–F8)

**Scope:** Resolve roles, registration and handoffs before implementing the final UI.

- Agreed on Caregiver (family or verified neighbor), Kader / Posyandu and simulated Puskesmas. The cadre registers and links Caregivers. Each user activates their own account and accepts consent.
- Defined one Daily Check per elder per WIB date, an independent 16:00 missed-check queue, cadre-owned resolution, optional referral and direct emergency access.
- Produced the local design reference `SigapLansia_Alur_APK_Lengkap.pdf`. The 15-page export was rendered and reviewed. That is document evidence, not an APK, UAT result or Firebase test.

**Carry-over:** The planned authentication, Firebase integration, Android build
and Web verification were not demonstrated on this date. They remain open.

## 12 December 2026 — Design audit and documentation alignment

**Objective:** make the three-role flow and Judge 1 follow-up requirements traceable
from product decisions to screens, data access, tests and daily delivery.

| Area | Actual work | Remaining implementation |
| --- | --- | --- |
| F1, F6, F7 | Defined cadre-only Caregiver registration, personal consent, four technical claims, verification, invitations and revocation. | Replace demo account selection with authenticated routing, scoped links and server checks. |
| F2, F3 | Aligned WIB dates, limits on Daily Check authors, P1/P2 priority, single-owner follow-up, 10-character observations and three outcomes. | Implement cloud persistence, sweep, queue, claim, atomic escalation and trigger tests. |
| F4, F5 | Specified six report states, assigned simulation, cadre-only closure, family edit rights and the offline emergency card. | Connect report and emergency actions, test role boundaries and offline behavior. |
| F8 and review | Mapped 48 Stitch screen references to intended destinations and added a daily GitHub handoff. | Implement guarded routes, isolated demo reset and actual release validation. |

**Evidence and checks**

- Reviewed the exported Stitch ZIP: 48 HTML screens. Static inspection found 136 local link/form targets and 13 fragment references without matching destinations in the export. These are reference issues, not measured Flutter failures. No export was edited.
- Matched [PRD](prd.md), [architecture](architecture.md) and [design](design_system.md) to the agreed workflow. Updated [team guidance](agents.md), [judging checklist](judging_checklist.md), [root](../README.md) and [app](../app/README.md) guides and this log.
- Compared the account matrix and baseline counts with [demo data](../app/lib/src/data/demo_data.dart) and the existing 14 test definitions. The 10 December results remain historical. This documentation change does not implement or certify any Flutter or Firebase feature.
- Documentation checks: eight Markdown files, 67 local references, table columns, code fences, embedded index JSON and coverage of all 48 Stitch screen IDs passed after correcting a missing table column. Reviewed the Pocket Book to separate the event minimum from the team's daily push policy.
- Added the initial [12–18 December rundown](RUNDOWN.md). The 13 December schedule revision below supersedes the original integration and test dates.
- Assistance: Codex reviewed the export and drafted the aligned documents. The team owns product decisions and final review.

**Next:** verify the local build on a device, then integrate the remaining
foundation in slice order. Do not represent the 18-elder demo seed, server
rules, OTP, alerts, emergency paths or Web build as delivered.

### First publication: deferred to the Stage 1 handoff

On 12 December the team chose to keep this documentation update local and
include it with the Stage 1 work. The descriptions below are review notes for
that handoff, not evidence of a commit or push. Use the actual commit and push
dates, then link the verified GitHub history.

| Scope | Proposed subject | Body for reviewers |
| --- | --- | --- |
| Android baseline | `feat(demo): add local caregiver checks and seven-day history` | Add synthetic accounts, consent, scoped records, one check per elder per WIB day, local persistence and tests. APK and Firebase verification remain open. |
| Documentation | `docs(progress): align three-role workflows and daily judging evidence` | Document cadre registration, neighbor limits, alert ownership, simulated referrals and the 48-screen handoff. Separate local progress from release targets. |

## 13 December 2026 · Stage 1 continuation

**Scope** · F1 and the elder directory portion of F7, slices 0–1. Judging
focus on functionality, reliability, engineering quality and daily progress.
The team chose local emulators because no cloud project was available.

- Added a [Flutter entry point](../app/lib/main_emulator.dart), bundled Poppins,
  Riverpod and guarded GoRouter routes for Caregiver, Kader and simulated
  Puskesmas. The previous device-only Daily Check remains separate.
- Added [18 synthetic seniors and eight identities](../functions/src/seed/gedongkiwoSeedData.ts)
  for Gedongkiwo. Implemented Kader registration, family linking, operational
  senior fields, coordinates, Maps links, consent and phone verification.
- Added [server checks](../functions/src/callables/access.ts) and
  [Firestore rules](../firestore.rules). Tested role, consent, unknown
  profiles, duplicate numbers, disabled and cross-area profiles, unverified
  neighbors and simulated nurse restrictions. Concurrent family links by
  two Kader produced one success and one conflict.

**Verification on Windows** · Flutter 3.44.6, JDK 21 and Firebase CLI 15.4.0.
The Functions emulator used the installed Node 24.11.1 with a runtime warning
because the project targets Node 22. Node 22 remains unverified.

| Check | Observed outcome |
| --- | --- |
| Functions TypeScript build and unit tests | Build passed. 3 of 3 passed. |
| Local Auth, Firestore and Functions | 3 of 3 integration scenarios passed in a disposable emulator run. |
| Flutter analysis and tests | No analyzer issues. All 20 default tests passed. |
| Web release build | Built locally from `lib/main_emulator.dart`. No Hosting deployment. |
| Chrome and FlutterFire | Passed [the compiled browser check](../app/test/emulator_browser.dart) against fresh local services. OTP, consent, the 18-record Kader directory, session and sign-out passed. The earlier Flutter browser test runner stalled before loading and was replaced. |
| Android | After interrupted downloads and a full disk during the universal build, removed temporary outputs. Built and inspected the ARM64 debug APK with the emulator entry point. The ARM64 release variant also compiled. It still uses debug signing and does not include the debug-only emulator HTTP policy. Use the debug variant for USB testing. |
| Device check | Flutter listed Chrome and Windows only. No physical installation, Maps handoff or device restart verified. |

**Open work** · Check the debug app on Android, including OTP, profile
confirmation and the original demo’s save/reopen scenario. Stage 1 stays
open pending device evidence. Synced Daily Check and alerts are subsequent
work. No real SMS, patient data, field validation or live referral was used.

**Review and publication** · Codex assisted with implementation, tests and
documentation. The team pushed [758fc45](https://github.com/Abib04/SigapLansia_Nocturne/commit/758fc454cde47c678bb3b2e1ca20c02de41f7c98) to `main` on 13 December 2026 WIB.
The remote branch and local HEAD matched at handoff. The first commit included
79 files across the local demo, Stage 1, tests and documentation.

## 13 December 2026 · Stage 2 Daily Check and missed-check detection

**Scope** · F2, F3A and the manual sweep in F8. Slices 2 and early 3 address
functionality, reliability and the first part of Judge 1’s follow-up request.

- The [Daily Check form](../app/lib/src/daily/check_panel.dart) records three
  answers with no defaults. The result includes author, WIB time and sync
  status. The complaint option opens an editable draft on this device.
- The [outbox](../app/lib/src/daily/outbox.dart) persists by user, senior and
  original WIB date. It retries after reopening, on resume, every 20 seconds
  while open and by request. The [callable](../functions/src/callables/checks.ts)
  checks current access, derives the flag and creates one immutable record.
  A second author sees the original check. A late check leaves the alert open.
- A [Firestore trigger](../functions/src/triggers/onDailyCheckWrite.ts) derives
  the last check and seven-day card summary. The Kader dashboard separates
  checked, missing and attention counts. Idle views refresh every minute.
- The [local scheduler](../functions/src/jobs/schedule.ts) and Kader-only
  [demo trigger](../functions/src/jobs/handlers.ts) use shared logic. The
  [retry engine](../functions/src/engines/fcmRetryEngine.ts) enforces leases,
  backoff, a three-attempt limit and expiry independent of alert status.

### Observed results on the local Windows workspace

| Check | Result |
| --- | --- |
| Flutter analysis and default suite | No analyzer findings. 28 tests passed, including two narrow-screen cases at 320 logical pixels with 130% text. The five-tap flow passed in widget tests. |
| Functions build and unit suite | TypeScript compiled. 7 tests passed, including all eight answer combinations, midnight WIB and retry timing. |
| Auth, Firestore and Functions | 3 access scenarios and 6 Stage 2 integration scenarios passed using fresh emulator data. An authorized family member and verified neighbor racing for the same senior produced one immutable record. |
| Kader demo trigger | 15 of 18 checked. Two concurrent requests produced 2 P1 and 1 P2 in total. Repeating the trigger produced zero new alerts. |
| Scheduled logic using test times | Tested 08:30 reminders, the 16:00 handler and five-minute retry selection. With one extra check before cutoff, only two P1 alerts were created. No 4th send, and expired alerts remained open. |
| Chrome and FlutterFire | The [browser test](../app/test/emulator_browser.dart) used real browser storage, injected a connection failure, reopened the queue, synced a late check and confirmed seven days of history and three open alerts on return to the Kader account. |
| Build variants | Web release and both ARM64 APK variants compiled from `lib/main_emulator.dart`. Use debug for local HTTP over USB. Release uses the development signing key and was checked for compilation only. |

**Limits** · No live 16:00 WIB observation or deployed Cloud Scheduler.
The emulator writes simulated notification receipts. No FCM delivery to a
phone has been verified. Flutter detected Chrome and Windows only. Physical
Android testing, real network interruption, cross-device sync and stopwatch
testing remain open. The project requests Node 22. The emulator used the
installed Node 24.11.1. [Steps to reproduce](FIREBASE_LOCAL.md).

**Handoff** · Codex assisted with code, tests and notes. Team review and
publication are pending. Next work covers Kader ownership, follow-up,
resolution and complaint submission. Suggested commit subject for this
increment is `feat(daily-check): sync caregiver checks and prioritize missed checks for Kader`.

## 13 December 2026 · Schedule revision

The team moved integration into Tuesday, 15 December to allow two full days
for testing and fixes before Friday. Codex aligned the [rundown](RUNDOWN.md),
[PRD](prd.md), [judging checklist](judging_checklist.md), [README](../README.md)
and this log. These are delivery targets. Test results will be recorded when observed.

## 14 December 2026 · Stage 1–2 regression fixes

**Scope** · F1, F2 and the directory in F7. The first four additional widget
scenarios reproduced failures in access handling, registration, form state
and search. An overlapping refresh also restored an assignment after a denial.

- [Daily outbox](../app/lib/src/daily/outbox.dart) removes the denied assignment
  from view before storage cleanup and requests an account check. Other queued
  observations remain separate. [Session state](../app/lib/src/access/session.dart)
  ignores older directory responses after a check or denial. A blocked account
  still leaves the protected screen.
- [Refresh](../app/lib/src/access/access_app.dart) keeps the active page mounted
  while loading. [Daily Check](../app/lib/src/daily/check_panel.dart) retains
  answers for the same assignment and shows the original record if another
  device has submitted it. Unsaved form choices are held in memory only.
- [Dashboard](../app/lib/src/access/dashboard.dart) uses the current assignment
  by ID and a single source for directory search text and filtering. Kader
  registration keeps a valid session during delayed profile reloads.

**Local verification** · Flutter analysis had no findings. All 41 tests passed,
including [eight new cases](../app/test/session_regression_test.dart). All four
original reproductions passed separately. TypeScript compiled, 7 Functions unit
tests and 9 Firebase emulator integration cases passed using synthetic data.
The [Chrome check](../app/test/emulator_browser.dart) passed Kader login, the
alert sweep, family login, offline queuing, reconnect, late check and sign-out.
Web release and ARM64 debug and release APKs built from `lib/main_emulator.dart`.
The local USB demo uses the debug APK. Release was compiled with development
signing and has no debug HTTP exception. No new APK was installed on a phone.

**Handoff** · Codex assisted with reproduction, implementation, tests and
documentation. Retest on a physical phone with a real connection interruption.
Team review and publication remain pending. Suggested commit subject
`fix(access): hide revoked assignments and preserve active forms during refresh`.

## 14 December 2026 · Stage 3 Kader follow-up and complaints

**Scope** · Complete the local missed-check follow-up loop for Judge 1 and
the direct complaint workflow in F4. The previous build detected missed
checks and saved local drafts. This increment adds ownership and a recorded
outcome that can be reviewed across signed-in clients.

- [Alert callables](../functions/src/callables/alertFollowUp.ts) validate
  area, ownership, method and a trimmed observation of at least 10 characters.
  One Kader claims the alert. An unreachable attempt keeps the same owner.
  The other choices close it as safe, link a complaint atomically or record
  emergency help. None creates a Daily Check.
- [Complaint callables](../functions/src/callables/complaints.ts) and the
  [report model](../functions/src/engines/complaintModel.ts) check current
  assignments, keep retry IDs, and append authors and times. The direct path
  records Submitted, Pending review, Follow-up and Resolved. The
  [session projection](../functions/src/callables/access.ts) and
  [Firestore rules](../firestore.rules) restrict reads. Direct writes are denied.
- The [alert screen](../app/lib/src/missed_alerts/follow_up.dart) shows WIB
  timestamps and elapsed minutes. The [report screens](../app/lib/src/complaints/reports.dart)
  support drafts, category, onset, caregiver tracking, Kader review, home
  visits and final notes. The dashboard refreshes open alert and report screens
  every 20 seconds when idle. A manual refresh is also available.

### Verification on Windows with synthetic data

| Check | Observed result |
| --- | --- |
| Flutter | Analysis clean. All 48 tests passed, including [seven Stage 3 tests](../app/test/cases_test.dart). The escalation flow passed at 320 logical pixels and 130% text. A failed emergency save left the alert open and showed the card and dialer button within the widget test's 500 ms animation window. No call was placed. |
| Functions | TypeScript build and 7 unit tests passed. Firebase emulators passed 3 access, 6 Daily Check and [6 case scenarios](../functions/test/cases.integration.cjs) using separate datasets. |
| Claims and escalation | Two simultaneous Kader requests produced one owner and a named conflict. Invalid escalation and an occupied report ID preserved the claim. Two identical retries produced one linked complaint. Permission loss blocked further reads. |
| Chrome | The [browser test](../app/test/emulator_browser.dart) ran against local Firebase. It exercised late sync, claim, escalation, direct closure, family timeline, a separate family submission and its visibility to Kader. |
| Builds | Android ARM64 debug and release APKs and Web release compiled from `lib/main_emulator.dart`. The USB demo uses the debug APK with local emulators. Release still uses development signing. |

**Limits and next work** · No new physical phone trial, dialer launch,
field timing or live push delivery was verified. The emergency panel uses
seven dates from the loaded session. The six-status display was checked
with a simulated timeline. Stage 4 covers referral and reply actions,
the persistent offline emergency card and neighbor invitation limits.

**Handoff** · Codex assisted with implementation, tests and documentation.
Review and push are pending. Suggested commit subject
`feat(follow-up): claim missed checks and track linked complaints to closure`.
The commit body should describe the transaction, denied cases, retry behavior,
verification and remaining device tests. Record the actual publication date.

## 14 December 2026 · Stage 3 emergency panel fixes

**Scope** · F3, AC3.4 and AC3.5, with F5 access controls. Technical slice 3.
The team prioritized reliability and privacy after two failures in six
additional laptop scenarios. A pending write blocked help, and an open
emergency panel kept showing personal details after assignment removal.

- The [access page](../app/lib/src/access/access_app.dart) and
  [dashboard](../app/lib/src/access/dashboard.dart) let the alert detail
  screen control which actions stay available. The [form controls](../app/lib/src/complaints/case_widgets.dart)
  prevent conflicting edits during a write. Both emergency shortcuts remain
  available. The lower one switches to view only until the request finishes.
- The [emergency panel](../app/lib/src/missed_alerts/follow_up.dart) checks
  the signed-in Kader, alert and senior against the current session. An
  updated address appears while the panel is open. A failed refresh preserves
  the loaded card. Confirmed assignment loss hides personal data and leaves
  the general dialer shortcut available. A blocked account exits the route.

**Local verification** · The two original failures passed on retest. With
the save still pending, both shortcuts showed the panel within the simulated
500 ms animation window. The test counted one write. After assignment removal
the panel contained zero matches for the former name and address.

| Windows checks with synthetic data | Result |
| --- | --- |
| Flutter | Analysis clean. 51 tests passed, including three new [permanent regression tests](../app/test/cases_test.dart). All six separate local scenarios also passed. |
| Functions | TypeScript compiled. All 7 unit tests and 15 emulator tests passed, covering access (3), Daily Check (6) and cases (6). The emulator used the installed Node 24. The deployment target is Node 22. |
| [Chrome](../app/test/emulator_browser.dart) | The FlutterFire scenario passed login, queued delivery, reconnect, late check, claim, escalation, direct closure, reporting and logout. The two panel failures were exercised in widget tests. |
| [Builds](FIREBASE_LOCAL.md) | Web release and Android ARM64 debug and release builds succeeded from `lib/main_emulator.dart`. Android reported a Kotlin Gradle plugin migration warning for the Firebase plugins. Release uses development signing. |

**Handoff** · Codex assisted with the fixes, tests and documentation.
No phone installation, real call or device timing check was performed.
Retest both shortcuts and loss of access on a physical device before the
demo. Review and publication are pending. Suggested commit subject
`fix(emergency): keep help available during saves and hide revoked details`.

## 15 December 2026 · Stage 4 integration on the local emulator

**Scope** · Nocturne workspace, F4–F6 and F8, slices 4–5. Reliability, access
control, usability and test evidence. On 14 December the team published
five Stage 2–3 commits through [1e38411](https://github.com/Abib04/SigapLansia_Nocturne/commit/1e3841101e561398b3f1a4545df134ecc5937c98).
The local branch and GitHub main matched at the start of Stage 4.

- **F4** · [Server transitions](../functions/src/callables/referrals.ts) and
  the [assigned inbox](../app/lib/src/complaints/referrals.dart) add the two
  missing steps to the report timeline. The server captures seven dated
  entries, reported medications and allergies. Only the assigned simulation
  account may send a coordination note. Only a Kader may close the case.
  Closure removes the snapshot from the simulation inbox. The referral
  form and reply use the same simulation badge as the inbox.
- **F5** · [Emergency help](../app/lib/src/emergency/help.dart) opens without
  a server request and keeps the dialer shortcut available with no card.
  [Local snapshots](../app/lib/src/emergency/card_cache.dart) follow the
  signed-in account. A confirmed unlink removes the copy on refresh.
  Only linked family members can change reported fields. The app offers a
  reviewable WhatsApp draft for a saved family contact and a Maps shortcut.
- **F6** · [Neighbor controls](../app/lib/src/volunteers/volunteers.dart)
  and [transactional invitations](../functions/src/callables/volunteers.ts)
  cover verification, decline, acceptance, cancellation and unlinking.
  Sending and accepting both require the senior to live alone. The
  server rechecks this if a Kader edits the profile after invitation.
  Concurrent attempts must preserve one pending invitation per senior
  and at most three active seniors per neighbor.
- **F8** · [Workflow fixtures](../functions/src/seed/fixtures.ts) include
  18 seniors, 15 checks today, two reports and one pending invitation.
  [Demo reset](../functions/src/callables/demoControls.ts) requires an
  authorized demo Kader, explicit opt-in and confirmation. Local drafts
  and Auth accounts persist. [Firestore signals](../functions/src/triggers/sessionChanges.ts)
  contain timestamps. Each client fetches its own authorized view.

**Local verification** · Windows, Flutter 3.44.6, Dart 3.12.2, Node 24.11.1
(runtime target 22), JDK 21 and Firebase CLI 15.4.0. See the
[reproduction steps](FIREBASE_LOCAL.md) and [APK hashes](uat_report.md).

| Check | Observed result |
| --- | --- |
| Flutter | Analysis clean. 60 tests passed, including nine [Stage 4 tests](../app/test/stage4_test.dart). Six supplemental local Stage 3 scenarios passed separately. |
| Functions and rules | TypeScript compiled. 7 unit tests and 21 integration tests passed across access (3), Daily Check (6), cases (6) and [Stage 4](../functions/test/stage4.integration.cjs) (6). The final Stage 4 run included simultaneous invitations to the same senior, concurrent acceptance at 2/3 and access removal after closure. |
| Chrome | The [FlutterFire test](../app/test/emulator_browser.dart) passed login, retry, sweep, alert follow-up, both closure paths, reply signal, saved card, invitation acceptance and logout. |
| Packaging | Web release, ARM64 debug and ARM64 release built from `lib/main_emulator.dart`. Android reported Kotlin Gradle Plugin migration warnings and an unchecked Firestore plugin operation. Release signing uses development credentials. |

The first Chrome run failed during Firestore initialization. The app now
uses an explicit default demo Firebase app and checks its project ID.
Regenerating the stale Web plugin registration included Firestore. Android
USB clients also need port 8080 forwarded. The first Web compilation
overlapped the eligibility filter edit. A clean Web compilation with
the Stage 4 build flag included the new filter. Both final APKs and
the Web bundle were checked for the updated empty-state text.

### Evening device verification and reset fix

At 20:24 WIB, 24 minutes after the target, the T4-D2 debug build installed
over the previous Xiaomi M2007J20CG build without clearing app data. The
[Android 12 engineering run](uat_report.md) covered all three roles and
both Caregiver subtypes. The final dashboard showed 15/18 checks and two
reports after reset.

**Finding and fix** · A reset left five simulated deliveries, including a
visible family reminder. [Fixture reset](../functions/src/seed/fixtures.ts)
now deletes simulated deliveries for the pilot's recipients and signals
their clients. The [regression](../functions/test/stage4.integration.cjs)
confirmed unrelated records survive. After the second Kader test account
activated, the local dispatcher accepted all three new alerts.

TypeScript compiled. All 7 unit tests and 7 Stage 4 integration tests
passed on the evening recheck. Across the day, 60 Flutter tests, 7 backend
unit tests and 22 integration tests passed, plus 6 supplemental Flutter
regressions. The Chrome scenario and device exercises are separate.
The fix changed only the server and tests. Both APK hashes stayed unchanged.

**Remaining evidence** · Run the [participant trials](uat_report.md) and
time the tasks. Verify the automatic 16:00 WIB sweep separately. No calls
or messages were sent. No cloud deployment, production signing or live
FCM delivery was performed. The [rehearsal draft](DEMO_SCRIPT.md) uses
the manual demo sweep.

**Contribution and publication** · Codex assisted with implementation,
tests, device operation and documentation. The team authorized publication
to main on 15 December. The commits cover server access, demo fixtures,
Flutter features, client tests, the reset fix and device evidence.
Record the verified public head in the next substantive log update.

## 15 December 2026 · FlutterFire registration and client startup

**Previous publication** · The Stage 4 handoff was verified on `main` at
[e20c928](https://github.com/Abib04/SigapLansia_Nocturne/commit/e20c928659003e7868c1b458264670b693229911).
This follow-up is local and has not been published.

**Scope** · F1, slices 0 and 1, technical implementation. Registered
Android and Web for SigapLansia and checked the development signing
certificate fingerprints. The [cloud entry point](../app/tool/main_cloud.dart.template)
passes generated options to [FirebaseGateway](../app/lib/src/access/firebase_gateway.dart)
on startup. The client keeps authentication verification enabled, uses the
callable SDK and scopes saved data by project. The cloud sign-in screen
omits emulator numbers, terminal prompts and USB troubleshooting.

**Windows checks** · Static analysis passed and all 64 Flutter tests passed.
The four new [tests](../app/test/access_test.dart) cover demo project rejection,
storage isolation, login copy and connection failures. The cloud Web release
compiled in its own directory. The first Chrome test runner could not load
the suite. A separate headless Chrome run of the compiled Flutter entry point
verified the Web app ID, project ID and signed-out login screen with no
emulator account shortcuts. It did not request a code.

The first Android release build was stopped under memory and disk pressure.
An isolated ARM64 test build succeeded with one Gradle worker, a 1.25 GiB
heap, minification and resource shrinking disabled. The Android package and
both signing fingerprints matched the registered development app. The main
Gradle settings were unchanged. A normal optimized cloud release and a
physical device test remain open. Both Stage 4 APK hashes still match the
[device report](uat_report.md).

**Limits** · No SMS, paid service activation, deployment or device replacement.
Cloud Phone Auth, assigned test identities, Firestore rules and a reviewed
server deployment are pending. The [backend](../functions/src/domain.ts)
still requires local emulators. Do not deploy demo reset or seed operations.
Codex assisted with registration, client changes, tests and documentation.
Team review and end-to-end verification remain open.

### Phone sign-in for the cloud test build

**15 December 2026 · F1 · Slice 1 · Functionality and reliability.**
The team showed Phone as enabled in Firebase Authentication and reported one
test number. The console screenshot confirms provider status only.
[Session validation](../app/lib/src/access/session.dart) and the
[login form](../app/lib/src/access/access_app.dart) now accept an opt-in list
of configured fictional numbers in the test build. Standard Indonesian
login and caregiver registration keep their existing validation. The feature
grants no roles and does not change Firebase app verification.

**Checks** · Flutter analysis passed and all 66 Flutter tests passed. The
[new cases](../app/test/access_test.dart) use a fake gateway for a single
number, invalid input, wrong codes, multiple numbers and mode isolation.
Web release and an isolated ARM64 test APK compiled with one illustrative
fictional number. Android used development signing, one Gradle worker and
disabled minification and resource shrinking in the temporary copy only.
The package name and signing fingerprints matched the registered Android app.
The existing demo APKs were preserved. No installation or SMS request was made.
Firebase verification, provisioning and a
cloud role session remain untested. Codex assisted with the local code,
tests and documentation. No publication or deployment was performed.

## 15 December 2026 · Ubuntu VPS deployment path

**Decision and scope** · F1–F7, implementation and reliability. The team
selected its existing Ubuntu 24.04 VPS for the API and WIB jobs while
retaining Firebase Auth and Firestore on Spark. The original emulator
remains available for F8. See the [architecture](architecture.md) and
[deployment runbook](VPS.md).

**Implementation** · [Server](../functions/src/vps/) exposes 20 authenticated
operations including Android device registration. It verifies Firebase ID
tokens and reuses the transactional role and assignment checks. The VPS
commits daily summaries with checks and runs the WIB jobs in one process.
The [Flutter client](../app/lib/src/access/firebase_gateway.dart) uses
HTTPS, conditional session refresh and optional Android FCM. The VPS
keeps [direct Firestore access closed](../deploy/firestore.vps.rules).
Operator setup provisions selected test identities and two synthetic
seniors without exposing a public seed, reset or manual sweep endpoint.

**Checks in Windows** · Analysis clean. 70 Flutter tests, 9 Node unit
tests and 8 [VPS integration scenarios](../functions/test/vps.integration.cjs)
passed. The latter used isolated Auth and Firestore emulators, concurrent
Daily Checks, denial paths, neighbor acceptance, missed checks, complaint
referrals, simulated FCM transport, and a clock restart after the 16:00
cutoff. The 30-file deployment archive passed checksum, offline production
dependency installation and module loading for all 20 routes. These checks
used Node 24 locally. The host target is Node 22.

Web and ARM64 builds compiled with an intentionally unreachable test
origin. The isolated APK build enabled the Android FCM code, used the
registered development certificate and disabled minification and resource
shrinking in the temporary copy. The package name and signing fingerprints
matched. The previous phone install was left intact.

**Pending** · The team requested installation after supplying SSH access
and an API hostname. No VPS was contacted. Live credentials, DNS, TLS,
service installation, profile provisioning, handset OTP, real push
delivery and off-USB testing remain unverified. No billing change, Git
commit or push was made. Codex assisted with implementation, tests,
packaging and documentation. Team review is pending.

## 16 December 2026 · VPS access and API domain preparation

**Scope** · Slice 6, F1–F7, technical quality and reliability. The team
chose a dedicated API domain. Added a separate [HTTP challenge site](../deploy/nginx-acme.conf.example)
for certificate validation, updated the [release allowlist](../deploy/pack.cjs)
and documented the DNS, HTTPS and renewal checks in the [runbook](VPS.md).

**Local verification** · TypeScript compilation and packaging passed.
The release archive contained 31 distinct allowlisted paths and matched
its SHA-256 checksum. Static checks confirmed that the HTTP template only
serves challenge files and that HTTPS proxies to loopback. Local Markdown
links resolved. Codex assisted with packaging, checks and documentation.

**Pending** · The first SSH connection was refused before authentication.
Confirm the SSH account, port and API hostname with the operator. No
server changes, certificate issuance, live Firebase provisioning or APK
installation in this step. Nginx validation on the target, renewal,
off-USB testing, team review and publication remain open.

## 16 December 2026 · Azure and Firebase pilot

**Scope** · Slice 6, F1–F3, technical quality and reliability. The operator
confirmed the Azure host, one family test number and the internal deployment.
Hermes installed the release. Codex compared all 31 release files against the
local project, verified both systemd units with their Node 22 path adjustment,
and installed the operator-provided Firebase Admin credential outside Git.
The root-owned file has mode 0600. The service reads it via systemd.

**Verification** · A temporary process read Firestore and queried Firebase
Authentication. The [pilot job](../functions/src/vps/provision.ts) exited
successfully. A separate read confirmed the family claim and profile,
two synthetic elders, one family link and no other pilot roles. The user
still needs to activate the account and give consent in the app.

The [API and WIB scheduler](../functions/src/vps/server.ts) started as a
single service enabled at boot. On the VPS, GET `/healthz` returned 200.
POST `/v1/getSession` without a token returned 401. The only API listener
was `127.0.0.1:8787`. The emulator-only manual sweep endpoint returned
404. A repeat check at 06:30 WIB found the same process, zero restarts
and no reported service errors. Read-only Firestore queries returned two
active elders for the scheduler and one for the family. Complaint and
retry queue queries also succeeded. The test did not trigger a reminder,
change the system clock or reboot the host.

## 16 December 2026 · Public API on HTTPS

**Scope** · Slice 6, F1–F3, technical quality and reliability. With operator
approval, Codex added one DNS A record for the API with a 300-second TTL.
All four authoritative nameservers returned the expected address. The root
domain was left untouched. Two separate Nginx virtual hosts handle HTTP
certificate challenges and the HTTPS API. The backend still listens on
loopback. The existing sites retained their configuration checksums and
the comparison site retained its certificate and HTTPS 200 response.

**Checks** · Certificate validation succeeded before issuance. From outside
Azure, [GET /healthz](https://api.sigaplansia.my.id/healthz) returned 200
with `ok: true`. An unauthenticated POST to `/v1/getSession` returned 401.
Plain HTTP access to `/healthz` and the HTTPS site root both returned 404.
The Certbot timer is active. The certificate has a dedicated deploy hook
that checks the Nginx configuration before reloading. The first renewal
simulation hit a staging rate limit. A retry after the requested delay
succeeded for the API certificate. The existing sites' configuration
checksums and the comparison site's TLS fingerprint still matched.

**Android test build** · Built the ARM64 release from the cloud entry
point with the new HTTPS origin, FCM enabled and one approved fictional
family number. A temporary build copy used a single Gradle worker with
minification and resource shrinking disabled. Verified the package ID,
development certificate, API origin, Firebase project and family number
in the APK. The original build and checksum are under `app/build/cloud_qa`.
No installation or production signing took place.

**Pending** · Scheduled job outcomes, phone sign-in, an authenticated Daily
Check over mobile data and FCM delivery remain unverified. See the
[deployment runbook](VPS.md). Team review and publication are pending.

## 16 December 2026 · Interactive website and pilot download

**Scope** · Help visitors explore the care workflow without a login.
The [landing page](https://sigaplansia.my.id/) uses Indonesian by default and
offers English. Visitors can rotate a phone, switch between three role
previews and try a Daily Check with synthetic data. Puskesmas remains a
simulation. Closing the dialog clears the answers. This path does not
contact the API, Firebase or an SMS service.

**Checks** · The release build validated the development-signed family
APK against its SHA-256. The local Chrome suite passed at
320, 360, 375, 390, 710, 768, 1024, 1280, 1440 and 1920 pixels. Checks
included both Daily Check outcomes, three role controls, drag rotation,
feature dialogs, FAQ, translation, mobile navigation, the download,
animated WebGL and fallback assets. The tablet layout was adjusted and
retested. These browser checks do not establish Android
login, a physical-device Daily Check or push delivery.

**Deployment** · The operator added the apex A record with a 300-second
TTL. The [public website](https://sigaplansia.my.id/) now redirects HTTP
to HTTPS and serves the approved family test APK. All 20 files in Azure
release `3be160a124c9f068` and their public downloads matched the build
manifest. The 28,103,998-byte APK had SHA-256
`c318a3199a8940bc50bfc5a5cab657bd86d9055f07985c408f96fb82f6a23f5d`.

**Live checks** · On 16 December WIB, `node test.mjs --public` passed at
all ten widths, including the direct demo link and APK download. The
certificate for the apex domain passed a Certbot renewal simulation.
The timer was active. The API health check and existing site returned
HTTP 200 with unchanged TLS fingerprints. Existing Nginx configuration
hashes matched before and after activation. The three pre-existing
Nginx warnings remained unchanged.

**Assistance** · Codex assisted with implementation, browser tests and
deployment. ImageGen created the static family illustration. Interactive
objects use Three.js geometry and a CSS phone. Team review and GitHub
publication of these changes are pending.

## 16 December 2026 · Interactive garden preview and deployment

The [landing page](https://sigaplansia.my.id/) now has an interactive garden
scene. A morning reminder opens Daily Check, the afternoon example
explains missing check-ins, and the night example opens the seven-day
summary feature. These are illustrated examples. The APK and server
schedule are unchanged.

Codex assisted with the layout, animated Three.js butterflies, controls,
deployment and browser tests. ImageGen created the garden and sky artwork.

**Local verification** · The release build and Chrome tests passed at
eleven viewport widths, including the time controls at 1366 × 768,
reduced motion and a WebGL-disabled phone viewport. All 24 files served
by the preview matched the build manifest.

**Azure deployment** · With operator approval, the [live website](https://sigaplansia.my.id/)
switched to release `fe792c37d1d417c3`. The previous release
`3be160a124c9f068` remains available for rollback. The switch preserved
the family test APK. No DNS, TLS, Nginx or API changes were needed.

**Public verification** · HTTP redirected to HTTPS. All 24 files downloaded
over HTTPS matched the SHA-256 manifest. Running `node test.mjs --public`
from `landing/` passed at eleven widths from 320 to 1920 pixels. Checks
included all three times of day, the [Daily Check demo](https://sigaplansia.my.id/#demo),
phone rotation, language switching, WebGL animation and fallback, and
the APK download. The API and the other monitored site retained HTTP 200
and their original TLS fingerprints. GitHub publication of this work and
physical Android pilot testing remain pending.

## 16 December 2026 · Four synthetic accounts and Android messaging

**Scope** · Slice 6, F1–F7, functionality and reliability. With operator
approval, Codex configured three additional fictional numbers in Firebase
Phone Auth. The family code is unchanged. All four codes are distinct
and remain in Firebase. The provisioning service created the missing
pilot slots and linked both seniors to Dewi. Each user must still confirm
their profile and consent. Bima needs Kader verification and an accepted
invitation to access an elder.

**Azure** · Verified identity, claim, phone and service area for all four
[accounts](VPS.md#four-account-android-pilot). Eight read-only queries
succeeded against cloud Firestore. The family has one link, the Kader
has two seniors, and the neighbor and simulated Puskesmas start with no
assignments. Scheduled jobs finished at 08:30:13 and 16:00:07 WIB. Two
open alerts predated the Kader account. Their original failed attempts
remain recorded.

**Recovery** · [Device registration](../functions/src/vps/push.ts) can
return an eligible open alert from today to the five-minute retry queue
when its assigned Kader registers. It preserves the alert ID, deadline and
three-attempt budget. The [Flutter client](../app/lib/src/access/device_push.dart)
checks permission after activation, shows status and retry, handles token
changes and disconnects on logout. Foreground messages request an
authorized dashboard refresh. The Android cloud target configures native
messaging before Dart starts.

**Checks** · Flutter analysis was clean. All 75 Flutter tests passed
after a [logout regression test](../app/test/device_push_test.dart)
exposed a wait for listener cleanup. Token removal now proceeds independently
of plugin cancellation. TypeScript compiled, 9 unit tests and 11
[VPS scenarios](../functions/test/vps.integration.cjs) passed. The latter
used isolated Auth and Firestore emulators and a simulated FCM transport.
They covered concurrent retries, denial paths, card visibility, a seven-day
referral round trip and rejection of queued checks after unlinking. Firebase
accepted an independent validation-only FCM request with HTTP 200. There
were zero registered devices and no notification was sent.

**Deployment** · Verified all 20 API routes and the 31-file package.
Only the compiled push handler and retry engine differed. Activated Azure
release `20261216T102735Z-d44a951fb28a` and retained
`20261215T190936Z` for rollback. External HTTPS health returned 200.
Unauthenticated session and device registration calls returned 401.
The API remained active with zero automatic restarts. DNS, Nginx,
the website, its family APK and other sites were unchanged.

**Client artifacts** · Flutter Web release compiled locally with the Azure
origin. The optimized Android ARM64 build used one Gradle worker and a 2 GB
heap in an isolated copy. The source hashes matched the workspace. Verified
the signature against the family APK, version code 2, Android permission,
five native Firebase resources, API origin and four fictional numbers.
The development-signed APK, digest and R8 mapping are in the ignored
`app/build/cloud_qa` directory. The website still serves its original APK.

| Artifact | Size in bytes | SHA-256 |
| --- | ---: | --- |
| `SigapLansia-Azure-Pilot-arm64.apk` | 21,367,239 | `79574780d0929122f8c28a1cef6cb38806fb7468bea6566f0a1e50d0a70418f7` |

The separate 18-senior demo passed all six [Daily Check regression
scenarios](../functions/test/daily.integration.cjs), including concurrent
sweeps, a late check, the retry limit and expiration. The Android build
reported Kotlin plugin migration warnings for three FlutterFire plugins.

**Handoff** · The operator deferred [handset testing](VPS.md#on-device-handoff).
Phone login, consent, mobile data, offline recovery and visible notification
delivery remain open. Real SMS is outside this pilot. Codex assisted with
the changes, tests, deployment and documentation.

### Pilot commits

The team authorized publication on 16 December 2026 WIB. Each commit
below describes the behavior changed and the checks performed.

| Commit | Change | Evidence |
| --- | --- | --- |
| [b16fe92](https://github.com/Abib04/SigapLansia_Nocturne/commit/b16fe924985477ba26d1ad6211de68665f218a8c) | Shared backend and transactional Daily Check summaries | Six emulator regression cases covered duplicate checks, late checks and retry limits. |
| [ae0a345](https://github.com/Abib04/SigapLansia_Nocturne/commit/ae0a345856fa5a81661ae387f006e46521301020) | Authenticated API, pilot accounts, WIB jobs and recovery of missed alerts | HTTPS health returned 200. Requests without a session returned 401. |
| [d35fbf4](https://github.com/Abib04/SigapLansia_Nocturne/commit/d35fbf465e0dcc80a806a22758d9aacefd28cb80) | Flutter cloud login, scoped offline storage and Android notifications | Web and ARM64 release builds compiled. Physical notification display is pending. |
| [d6db2e4](https://github.com/Abib04/SigapLansia_Nocturne/commit/d6db2e46838c9181a2fcb9f7216a861f96758c91) | Test coverage for roles, consent, reminders, referrals and revoked access | 75 Flutter tests, 9 Node tests and 11 isolated VPS scenarios passed. |
| [dfbb86c](https://github.com/Abib04/SigapLansia_Nocturne/commit/dfbb86cf0764654d74687df1dab21e904f781635) | Ubuntu packaging, service templates and deployment instructions | Verified the 31-file archive and retained the previous Azure release for rollback. |

## Remaining daily targets (WIB, planned)

The [team rundown](RUNDOWN.md) contains time blocks, screen IDs, acceptance
checks and the fallback plan. Follow the [technical gates](agents.md) in order.
Record blocked work here instead of moving unverified features into the test window.

| Date | Target | Evidence to capture |
| --- | --- | --- |
| 12 Dec | Stage 1: foundation, cadre registration and registered access | Device build and restart, Firebase readiness, personal consent, role and link checks. First publication deferred to the Stage 1 handoff. |
| 13 Dec | Daily Check, seven-day summary and missed-check detection | Duplicate and offline cases, P1/P2 order, scheduled versus demo sweep results. |
| 14 Dec | Cadre follow-up and complaints | Two-cadre conflict, notes, three outcomes and linked complaint rollback. |
| 15 Dec | Complete features and integration by 20:00. Install the test build. | Build ID, device, setup, test accounts, offline card, neighbor limit and repeatable three-role demo. |
| 16 Dec | User testing, fixes and retests. | Task times, assistance, failures and outcomes after each fix. |
| 17 Dec | Integration tests, fixes, regression and final build. | Permissions, offline and concurrency results, device reinstall, final build ID, report and remaining limitations. |
| 18 Dec | Final build ready in the morning. Rehearse, check links and submit. | Verified package, signed-out link checks and submission receipt. Target 18:00 WIB. Official cutoff 23:59 WIB. |

## Daily handoff template

Append one dated entry for each day of real work. Keep planned and verified
work separate. Record publication evidence after confirmation, not in advance.

```text
Date (WIB) / contributor:
PRD IDs / technical slice / judging criterion:
Objective and previous behavior:
Implemented or reviewed today, with paths:
Checks, exact outcomes and device or environment:
Blockers, known limits and next action:
AI assistance and team review:
Commit subject: type(scope): concrete change
Commit body: why, what changed, checks, remaining gaps
Publication: branch, actual push date and verified SHA/link or failure reason
```

Use [the GitHub handoff steps](agents.md) each workday. A later log entry may
link the preceding push; no empty commits or timestamp changes are needed.
