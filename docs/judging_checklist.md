# Final Judging Criteria & Submission Checklist — SigapLansia (STACK 2026)

- **Reference:** `STACK 2026 Final Day Pocket Book` (Official Rules & Evaluation Rubric)
- **Team Name:** `Nocturne` *(must match previous stages exactly)*
- **Selected Case:** Case 2 — Stronger Communities and Everyday Services
- **Hard Submission Deadline:** Friday, 18 December 2026, 23:59 WIB *(Internal Target: 18:00 WIB)*
- **Final Day:** Saturday, 19 December 2026 — Auditorium IPTEKS, CC Timur ITB, Bandung *(Offline Pitching Only: 10-min Pitch & Live Demo + 10-min Q&A in English)*
- **Synchronized With:** `docs/prd.md`, `docs/architecture.md`, `docs/design_system.md`, and `docs/agents.md`

**Deployment evidence** · The 15 December [VPS decision](VPS.md) moves
the three scheduled tasks into Node.js. Show the emulator and VPS test
results separately. Report live OTP, device FCM, and laptop-independent
operation only after they have each been observed.

---

## 1. Official 7-Criteria Evaluation Matrix (Total 100%)

The weights describe the event rubric. The proof column is Team Nocturne's target, not a list of completed results. See the [actual log](DEVELOPMENT_LOG.md), [current demo](../app/README.md) and [screen map](design_system.md).

| # | Official Criterion | Weight | Official Description | Concrete Proof Required in SigapLansia (Code / Repo / Demo) |
| :-: | :--- | :-: | :--- | :--- |
| **1** | **Functionality & Reliability** | **30%** | The core flow works consistently in the main usage scenario. | • Exercise all three product roles, including family and neighbor Caregiver permissions. Show cadre registration, personal consent and restricted access.<br>• **Centerpiece (Judge 1):** `Daily Check for elder A` -> `16:00 WIB sweep for unchecked elder B` -> `Cadre Acknowledge` -> `Follow-Up` -> `Resolved / Auto-Escalate to Complaint / Emergency 119`.<br>• Read a cached seven-day card offline, then demonstrate opening the dialer without placing a call. |
| **2** | **Problem Fit & Usefulness** | **20%** | The product addresses a demonstrated need within the chosen case. | • Models **Kelurahan Gedongkiwo, Mantrijeron, Yogyakarta** (18 synthetic profiles, 5 lone elders).<br>• Enforces **P1 Lone Elder** priority, **3-elder volunteer cap**, **non-diagnostic guardrails**, and **PSC 119 YES** shortcut. |
| **3** | **Technical Quality** | **15%** | Appropriate architecture, maintainability, data handling, and implementation choices. | • Clean feature-first Flutter + Riverpod architecture.<br>• Least-privilege `firestore.rules` (default deny, scoped referral reads, subcollection isolation on `emergency_cards/current`, zero NIK).<br>• Transactional concurrency (`acknowledgeMissedAlert`, `resolveMissedAlert`, `respondVolunteerInvitation`).<br>• Three deterministic server jobs (`push_attempts <= 3` + lease). |
| **4** | **Usability & Accessibility** | **10%** | Understandable interactions, clear feedback, and consideration of intended users. | • Light Mode High-Contrast (`Poppins` bundled offline, `>= 48dp` tap targets, zero overflow at `1.3x` font scale).<br>• Explicit Loading / Empty / Error (Retry) / Success states.<br>• Visible `SIMULATED V1 WORKFLOW` badges on Nurse screens. |
| **5** | **Validation & Impact** | **10%** | Credible tests, honest limitations, and measurable or testable benefits. | • Automated unit tests (`missedCheckEngine`, `fcmRetryEngine`) & Firestore Rules tests.<br>• Structured UAT (`docs/uat_report.md`) recording actual stopwatch metrics (`Daily Check < 30s`, `Emergency Launch < 1m`, task completion rate `>= 90%`).<br>• Honest `Known Limitations` in `README.md` & Pitch Deck. |
| **6** | **Development Progress** | **10%** | Substantive, traceable progress from the semifinal version up to the 18 December submission. | • Dated log, reviewed daily GitHub pushes and descriptive commits tied to actual changes. Report gaps honestly.<br>• Clear *Before (Semifinal Figma)* -> *After (18 Dec Working App + Judge 1 Closed-Loop)* changelog in `README.md` & Pitch Deck. |
| **7** | **Pitch & Technical Understanding** | **5%** | Clear demonstration and convincing team answers. | • 10-min English pitch + live demo (physical Android via `scrcpy` + Web Hosting fallback).<br>• All 4 members (Rayhan, Amelia, Calista, Mufti) understand core flows & can answer random technical Q&A from judges. |

---

## 2. Development progress evidence (10%)

The Pocket Book assesses **substantive, traceable progress** from semifinal to
submission. Daily GitHub pushes are the team's process for showing that progress.
Use [the delivery protocol](agents.md) and [daily log](DEVELOPMENT_LOG.md).

- [ ] For each workday: record scope, contributor when known, affected files, observed results, limitations and next action. Distinguish design work, implementation, tests and release.
- [ ] Review the staged diff. Use a scoped commit title and a body with what changed, why, checks and gaps. Push reviewed work each day and verify the remote branch. No backdating, invented results or empty progress commits.
- [ ] Link substantive commits to the matching log entry and README milestone. For the first publication, distinguish earlier local work from the actual publication date.
- [ ] Show the semifinal starting point and the working final increment side by side. Rehearse Judge 1's missed-check case with **two different elders** so the submitted check cannot suppress the intended alert.
- [ ] Record design and coding assistance separately from team review, hands-on testing and actual participant feedback. Never mark a criterion complete on screenshots alone.

---

## 3. Measurable UAT Protocol (`docs/uat_report.md` Blueprint — 10% Validation Weight)

Follow the [team schedule](RUNDOWN.md) for Slice 6. Install the integrated test build by 20:00 WIB on 15 December. Run user and integration tests, fix issues and retest on 16–17 December. Complete regression checks on 17 December so the final build is ready by Friday morning, 18 December. Create `docs/uat_report.md` when testing begins. For each anonymized trial record build SHA, date, device, role, task, completion, elapsed time, assistance, errors and retest. Report denominators and missing tests. Targets are not measured results.
- **Access prerequisite (F1/F6/F7)** — Verify Kader-only sign-up, empty new Posyandu, phone-bound invitations, no cross-area access and no role picker. A Kader registers a family, a neighbor and one Puskesmas contact. Check consent, neighbor verification, decline, pause and restore. Record a successful real SMS separately from emulator and pilot results.
- **Scenario A (Daily Check & Missed-Check Closed-Loop):** Stopwatch Daily Check (`Target < 30s`), trigger sweep -> verify `P1` Lone Elder pinned first -> test concurrent cadre `Acknowledge`, owner, method, 10-character notes and timestamps. Test all three outcomes and rollback of a failed escalation. Unreachable and late checks must not silently close the alert.
- **Scenario B (Complaint Queue & Simulated Nurse Referral):** Unassisted completion rate (`Target >= 90%`) across Submit -> Cadre Follow-Up -> optional referral -> assigned simulated Puskesmas reply -> cadre closure. Check all six statuses, full seven-day context, allergies and non-diagnostic copy. Also test direct resolution.
- **Scenario C (Offline Emergency Support & Volunteer Cap):** Stopwatch Emergency screen -> `tel:119` (`Target < 60s`), verify Airplane Mode 7-Day Card readability, verify a fourth link is rejected and only family can edit reported fields. Exercise no cache, Maps fallback and WhatsApp to a saved contact.

---

## 4. Final Submission & Pitch Deck Checklist (Zero-Penalty Gate — 18 December 2026)

### A. Submission links and working prototype (18 Dec, 23:59 WIB; internal target 18:00 WIB)

- [ ] **Event minimum:** demonstrate at least one complete working core user flow. Record the tested build and actual result. The team's end-to-end follow-up target goes beyond this minimum.
- [ ] Test links from a signed-out session. Submit the required links on the official STACK site and retain the submission receipt.
- [ ] **Repository Link (REQUIRED):** Public / `Anyone with the link`, exact team name `Nocturne`, zero secrets, zero `*.fig` binaries.
- [ ] **Repository guide:** Setup instructions, demo access and known limitations. For team evidence, add verified synthetic access for the three roles and both Caregiver types, the semifinal-to-final changelog (Judge 1 follow-up), material AI disclosure and a view-only semifinal design link.
- [ ] **Deployment Link (OPTIONAL — TARGET):** Live Firebase Hosting Flutter Web URL (`Anyone with the link`) + Release Android APK.
- [ ] **Presentation Deck Link (REQUIRED):** Google Drive PDF / Canva / Google Slides (`Anyone with the link`).

### B. Presentation Deck Rules (100% English)
- [ ] **Max 15 Counted Slides:** `Cover` and `Appendix` NOT counted; **Closing / Thank You slide IS counted**.
- [ ] **Mandatory Logos (`s.id/AssetsSTACK2026`):** GDGoC ITB and STACK 2026 on **every slide including the cover**, consistent size and position, never stretched, recolored or cropped. Use the recommended top-left and top-right placement respectively. Team layout: **16:9**.
- [ ] **Recommended Sections Covered:** Cover, Team & Selected Case, Problem & Evidence, Target Users, Proposed Solution, Demonstration Flow, Technical Approach, Validation & Impact, Development Progress & Next Steps, Appendix (Q&A diagrams).

### C. Final Day Hardware & Demo Readiness (19 December, 07:30 WIB, CC Timur ITB)
- [ ] Laptop + charger + HDMI/USB-C adapter + Android demo handset + USB cable (`scrcpy`) + 4G/5G hotspot backup.
- [ ] Confirm isolated demo mode before `resetDemoSeed`. Verify 18 synthetic elders, three unchecked (two P1, one P2), two active complaints and one pending invitation. For the check demonstration choose a fixture that preserves an unchecked lone elder for the sweep.
