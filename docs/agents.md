# AGENTS.md — Engineering Governance & Execution Rules for SigapLansia

Read this file, [PRD](prd.md), [architecture](architecture.md), [design system](design_system.md) and [judging checklist](judging_checklist.md) in full before changing the project. Review the [daily log](DEVELOPMENT_LOG.md) for unfinished work and the [README](../README.md) for the runnable baseline. These documents describe V1 targets unless explicitly marked as verified.

**Product decision · 16 December 2026** — The cloud client has three roles. A Kader can register a new, empty Posyandu or join by phone-bound invitation. The Kader manages Caregivers (family or verified neighbor) and the designated Puskesmas contact. Both sign in by registered phone and confirm their own details and consent. Assign roles and Posyandu membership on the server. Keep simulated accounts and quick-fill confined to local test builds. The previous four-account pilot was retired at the owner's request. Treat Stitch layouts as visual references.

---

## 1. Non-Negotiable Architecture & Product Rules

1. **Zero In-Product AI:** Never integrate any LLM, Gemini API, OpenAI API, or ML diagnostic package inside the Flutter client or server operations. All business logic MUST remain deterministic and auditable.
2. **Strict Non-Diagnostic Boundary:** Never infer diagnoses, give treatment instructions or show clinical risk scores. Label synthetic family-reported facts and simulated coordination notes clearly.
3. **Adaptive SDK Configuration:** Before generating `pubspec.yaml` or `functions/package.json`, inspect the local environment (`flutter --version`, `dart --version`, `node --version`, `firebase --version`). Match Dart SDK constraints and resolve compatible stable package versions without breaking local builds.
4. **State Management & Routing:** Use **Flutter Riverpod** (`flutter_riverpod`) and **GoRouter** (`go_router`). Do not mix Provider, GetX, or Bloc into the codebase.
5. **Dual Target Readiness:** Every screen and service MUST compile cleanly for both **Android (`flutter build apk --release`)** and **Web (`flutter build web --release`)**. Guard mobile-only calls cleanly so Flutter Web never crashes at runtime.
6. **Rubric Alignment:** Prioritize engineering trade-offs strictly by the official weights in `docs/judging_checklist.md` (*Functionality & Reliability 30%*, *Problem Fit 20%*, *Technical Quality 15%*, *Usability 10%*, *Validation 10%*, *Development Progress 10%*, *Pitch 5%*).

---

## 2. Hard Security, Privacy & Concurrency Rules (Zero-Tolerance)

1. **NO Hardcoded Secrets or Binaries:** Never commit Firebase Admin service account JSON keys, `.env` files containing private tokens, keystore passwords, or `*.fig` binaries. Maintain `.gitignore` and `.env.example` strictly.
2. **NO Wildcard Firestore Rules:** `allow read, write: if true;` is STRICTLY FORBIDDEN even during development. Use the least-privilege RBAC rules defined in `docs/architecture.md`.
3. **NO Client-Side Role Elevation:** Client code must NEVER write `role`, `assigned_elder_count`, `seven_day_summary`, `push_status`, or `push_attempts`. All privileged state transitions run through authenticated server operations. The [VPS](VPS.md) and Firebase emulator share the TypeScript handlers in `functions/src/callables/`.
4. **Atomic Concurrency Enforcement:**
   - Claiming a Missed-Check Alert (`acknowledgeMissedAlert`) MUST use a Firestore Transaction checking `status == 'open'`.
   - Escalating a Missed-Check Alert to a Complaint (`resolveMissedAlert`) MUST update `alerts/{id}` and create `complaints/{new_id}` atomically in the same transaction.
   - Accepting a Volunteer Invitation (`respondVolunteerInvitation`) MUST check `assigned_elder_count < 3` inside a Firestore Transaction.
5. **Privacy Minimization (UU No. 27/2022):**
   - NEVER add a `nik` field to `emergency_cards/current`.
   - NEVER include elder full names, symptoms, or addresses in FCM push notification `title`/`body` payloads (generic notification copy only).

---

## 3. UI & Design System Rules

1. **Exact Tokens Only:** Use ONLY colors, radii, spacing, and `Poppins` text styles defined in `app/lib/src/theme/` (derived from `docs/design_system.md`). Do not invent arbitrary hex codes or apply dark glassmorphism.
2. **Offline Font & Card Guarantee:** Bundle `Poppins` `.ttf` files in `app/assets/fonts/` and persist the latest `emergency_cards/current` snapshot in `shared_preferences` alongside Firestore offline persistence per signed-in user and elder. Test offline and missing-cache states. Never block direct help on a cache read or claim a connected call.
3. **Accessibility Minimums:** Every clickable control must be at least `48x48dp`. Every async widget must handle `loading`, `error` (with Retry), `empty`, and `data` states.
4. **Visible Simulation Disclosure:** Every Simulated Puskesmas Nurse screen and nurse reply card must display the `SimulatedWorkflowBadge` (`SIMULATED V1 WORKFLOW`).

---

## 4. Delivery order and evidence

Work in order. Day labels are progress reports, not completion certificates. Document a partial slice and carry it forward instead of skipping its checks. The current local demo predates the final integration gates.

- **Slice 0 — Foundation & Governance:** Initialize Flutter app (Android + Web) + Firebase config + `docs/` + `firestore.rules` + `firestore.indexes.json` + `.gitignore` (excluding `*.fig` and `_design_refs/`) + `.env.example` + initial `README.md` + `AppTheme` (`Poppins` + Material 3 Light tokens) + `functions/` TypeScript setup with `gedongkiwoSeedData.ts`.
- **Slice 1 — Auth RBAC & Elder Core:** Cadre-only elder and Caregiver registration + family linking + `+62` Phone OTP + demo-only quick-fill + personal consent + GoRouter three shells / four permission claims + Maps. Block unverified or unlinked access. Test disabled, missing and cross-area profiles.
- **Slice 2 — Daily Check & Derived 7-Day Summary:** Linked Caregiver only: 3-question visual Daily Check (<30s), one per elder per WIB date + offline outbox and conflict handling + `onDailyCheckWrite` Cloud Function syncing `emergency_cards/current.seven_day_summary`.
- **Slice 3 — Missed-Check Engine & Closed-Loop Follow-Up *(Judge 1 Centerpiece)*:** Pure `missedCheckEngine.ts` + `fcmRetryEngine.ts` + 3 scheduled server jobs + `triggerDemoMissedCheckSweep` + `acknowledgeMissedAlert` + `resolveMissedAlert` + `MissedCheckQueueScreen` + `MissedCheckFollowUpSheet`. Prove P1/P2 ordering, single ownership, method, 10-character minimum, three outcomes, late check and retry behavior.
- **Slice 4 — Complaint Queue & Simulated Nurse Referral:** Submit Complaint + 6-state Complaint Queue + Cadre Follow-Up/Home Visit + Refer to Nurse + assigned simulated Puskesmas inbox, coordination reply and cadre-only final resolution.
- **Slice 5 — Emergency Support & Volunteer 3-Elder Cap:** 6 Danger Signs + Offline 7-Day Emergency Card + `tel:119` & WhatsApp `wa.me` + cadre verification/invitation + `respondVolunteerInvitation` (3-elder cap). Only linked family edits reported card data. Test decline, unlink and concurrent acceptance.
- **Slice 6 — Testing, Hardening & Deployment:** Unit tests (`missedCheckEngine`, `fcmRetryEngine`), Firestore Rules emulator tests, `resetDemoSeed`, `docs/uat_report.md` template/results, Android Release APK + Firebase Hosting Web Deployment, and final `README.md`.

---

## 5. Verification before reporting completion

| Change | Required evidence |
| --- | --- |
| Documentation or design review | Validate local links, screen IDs and role/state terminology. Check claims against the repository and dated evidence. Record untested items. |
| Flutter implementation | From `app/` run `flutter analyze` and `flutter test`. Exercise the changed path and error cases. Verify Android and Web release builds when targets are available. |
| Functions or authorization | From `functions/` run `npm run build` and `npm test`. Exercise both allowed and denied cases in the Firebase emulators, including concurrency. |
| Technical slice completion | All applicable gates above plus both Flutter and Functions checks, review of changed files and a clean secret/artifact check. A missing required target is a blocker, not a pass. |

A daily documentation update or working increment may be pushed while a technical slice remains open. Do not treat a documentation review as a passing app build or invent device/UAT results.

## 6. Daily GitHub delivery (team policy, WIB)

1. **Start:** inspect `git status -sb`, the upstream and the latest [log entry](DEVELOPMENT_LOG.md). Pick one reviewable deliverable and the matching PRD ID, slice and rubric criterion. Keep unrelated work separate.
2. **Record:** update the daily log with date, owner if known, intent, actual changes, affected files, checks and observed results, blockers, next action and material AI assistance. Update the README changelog for user-visible or milestone changes.
3. **Review:** stage named files only. Inspect `git diff --cached --stat`, `git diff --cached --check` and the staged diff. Exclude secrets, local SDK settings, build output, temporary renders, raw design archives, `*.fig` and `_design_refs/`.
4. **Commit and push daily:** the reviewer authorizes publication. Use a focused Conventional Commit with a body describing behavior, verification and limits. Push the reviewed commits to the team's GitHub branch on the actual workday. No unattended commits or pushes without explicit team authorization.
5. **Verify:** compare `git rev-parse HEAD` with the branch at `git ls-remote --heads origin main` for the current main workflow. Record the actual commit link or failed push in the handoff. Add a confirmed reference to the log in the next substantive update; do not amend history to include a commit's own SHA.

Work dates and publication dates can differ. Never fabricate earlier commits,
backdate timestamps, force-push over team history or pad the log with empty commits.
If offline or blocked, record why, then publish the real pending work on reconnection.

Suggested scopes: `chore(init)`, `feat(auth)`, `feat(daily-check)`,
`feat(missed-alerts)`, `feat(complaints)`, `feat(emergency)`, `test(rules)`,
`docs(progress)`. Only describe changes actually included in that commit.
