# Development log · SigapLansia

Team Nocturne · STACK 2026 · Dates use Asia/Jakarta (WIB).
[Project overview](../README.md) · [Product requirements](prd.md) · [Delivery rules](agents.md) · [Judging evidence](judging_checklist.md)

## Evidence index

| Work date | Deliverable | What a reviewer can inspect | Publication evidence |
| --- | --- | --- | --- |
| 10 Dec 2026 | Local Android baseline | [Demo setup](../app/README.md), [repository](../app/lib/src/data/care_repository.dart), [tests](../app/test/) | Local work; no same-day commit recorded. |
| 11 Dec 2026 | Product decisions and 15-page workflow | F1, F6 and F7 in the [PRD](prd.md); source: team workflow PDF dated 11 Dec | Design work; no same-day commit recorded. |
| 12 Dec 2026 | Stitch review and documentation alignment | [Screen map](design_system.md), [authorization contract](architecture.md), [review checklist](judging_checklist.md) | Local only. The team deferred the first commit and push to the Stage 1 handoff. |
| 13 Dec 2026 | Stage 1 continuation · F1, F7 | [Emulator setup](FIREBASE_LOCAL.md), [Flutter access](../app/lib/src/access/), [Functions tests](../functions/test/) | Local work. No commit or push. |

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
- Added the [12–18 December rundown](RUNDOWN.md): feature work ends on 15 December, integration is on 16 December and testing is reserved for 17–18 December. This is a plan, not a feature delivery record.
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
documentation. Team review is pending. No commit, push or publication.
Proposed subject for handoff: `feat(access): register caregivers and gate synthetic senior records in Firebase emulators`.

## Remaining daily targets (WIB, planned)

The [team rundown](RUNDOWN.md) contains time blocks, screen IDs, acceptance
checks and the fallback plan. Follow the [technical gates](agents.md) in order.
Record blocked work here instead of moving unverified features into the test window.

| Date | Target | Evidence to capture |
| --- | --- | --- |
| 12 Dec | Stage 1: foundation, cadre registration and registered access | Device build and restart, Firebase readiness, personal consent, role and link checks. First publication deferred to the Stage 1 handoff. |
| 13 Dec | Daily Check, seven-day summary and missed-check detection | Duplicate and offline cases, P1/P2 order, scheduled versus demo sweep results. |
| 14 Dec | Cadre follow-up and complaints | Two-cadre conflict, notes, three outcomes and linked complaint rollback. |
| 15 Dec | Simulated referral, emergency and neighbor limits. End feature work by 20:00. | Closure by cadre, offline card, rejection at capacity and a repeatable demo. |
| 16 Dec | Integrate and prepare the test candidate. No new features. | Build ID, device install, demo fixtures, instructions and known gaps. |
| 17 Dec | User and integration testing | Observed task times, permission and offline cases, blockers and retests. |
| 18 Dec | Regression and submission | Final build, test report, signed-out link checks and submission receipt. Aim for 18:00; official deadline 23:59 WIB. |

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
