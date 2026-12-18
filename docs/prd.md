# Product Requirements Document (PRD) — SigapLansia (Final V1 MVP)

- **Project Title:** SigapLansia: A Caregiver Network for Sick Elders Cared for at Home
- **Tagline:** Your Daily Lifeline for Elder Care
- **Team:** Nocturne (Universitas AMIKOM Yogyakarta)
- **Competition:** STACK 2026 — GDGoC ITB (Case 2: Stronger Communities and Everyday Services)
- **[Delivery plan](RUNDOWN.md)** · Integrated test build by 20:00 WIB on 15 December. Test, fix and retest on 16–17 December. Final build ready by Friday morning, 18 December.
- **Submission target** · Friday, 18 December 2026 at 18:00 WIB. Official cutoff at 23:59 WIB.
- **Final Day Format:** Saturday, 19 December 2026 — Offline Pitching Only at Auditorium IPTEKS, CC Timur ITB (10-min Pitch & Live Demo + 10-min Q&A in English)
- **Revision** · 16 December 2026 · Added the Kader sign-up and Posyandu access model. The [development log](DEVELOPMENT_LOG.md) separates local checks from deployment.
- **Companion documents:** [Architecture](architecture.md) · [Screen map](design_system.md) · [Delivery stages](agents.md) · [Judging](judging_checklist.md)

---

## 1. Executive Summary & Final Phase Objectives

**16 December account changes** · The [regular cloud build](VPS.md#phone-registration-build)
supports independent Posyandu teams and one Puskesmas contact per team.
Phone verification proves control of a number. It does not certify staff
credentials or an official relationship with a health facility. The named
location, synthetic accounts, simulated nurse and testing requirements
elsewhere in this document refer to the competition pilot. Keep personal
health data out of trials. See F1 for the updated registration flow.

**15 December deployment decision** · The [VPS pilot](VPS.md) keeps Firebase
Authentication, Firestore and optional Android FCM. The Ubuntu service
hosts the TypeScript operations and WIB schedule. F1–F7 retain their role
and consent requirements. F8 is limited to the isolated emulator. Live
deployment and physical delivery must be verified separately.

SigapLansia coordinates home care for elders in **Posyandu Melati, Kelurahan Gedongkiwo, Kemantren Mantrijeron, Yogyakarta**. Three roles share one workflow: **Caregiver**, **Kader / Posyandu** and **Puskesmas (simulated)**. Family and verified neighbors are two Caregiver types. The target stack is Flutter and Firebase; all decisions are deterministic. No in-product AI or medical diagnosis.

A Kader creates or joins a Posyandu, then registers seniors, Caregivers and a Puskesmas contact. A Caregiver signs in and confirms their own profile and consent. A linked Caregiver records a Daily Check or submits a concern. A missed check creates a separate Kader task. A Kader follows up and records the outcome, optionally routing a concern to the assigned Puskesmas. Emergency help is reachable without waiting for a report, referral or response.

### Final Phase Strategic Mandate (Aligned with 100% Official Rubric & Semifinal Judge Feedback)
1. **Close Semifinal Judge 1 Gap (Highest Priority):** Implement the complete **Closed-Loop Missed-Check Follow-Up Workflow** (`open` -> `acknowledged` -> `resolved_safe` / `escalated_to_complaint` / `emergency_triggered`) with atomic concurrency protection and SLA response timestamps.
2. **Prove Functionality & Reliability (30% Weight):** Deliver an end-to-end, crash-free working prototype across all core flows (Daily Check, Missed-Check Closed-Loop, Complaint Queue & Simulated Referral, Offline 7-Day Emergency Card + PSC 119).
3. **Uphold Clinical, Legal & Privacy Boundaries (20% Problem Fit + 15% Technical Quality):** Enforce least-privilege Firestore Security Rules, strict non-diagnostic UI copy, explicit `SIMULATED V1 WORKFLOW` badges for Puskesmas Nurse flows, and UU No. 27/2022 (PDP) data minimization (synthetic data only; zero NIK on Emergency Cards; generic FCM notifications without lock-screen PHI).
4. **Ensure Field Usability & Accessibility (10% Weight):** Maintain Light Mode High-Contrast (`Poppins` bundled offline, `>= 48dp` tap targets, explicit loading/empty/error/success states).
5. **Demonstrate Measurable Validation & Traceable Progress (10% Validation + 10% Progress + 5% Pitch):** Push reviewed changes to GitHub each working day through 18 December with a dated log, commit description, checks and remaining work, backed by automated deterministic logic tests, Firestore Rules tests, measurable UAT metrics (`docs/uat_report.md`), and honest `Known Limitations`.

---

## 2. Hard Scope Boundaries & Safety Guardrails

| Boundary | Mandatory Rule | Enforcement Layer |
| :--- | :--- | :--- |
| **Non-Diagnostic Rule** | Zero medical diagnoses, zero disease probability scores, zero prescription/treatment advice. All check-ins and danger signs record observations and route human coordination only. | UI copywriting, Code review, Static checks |
| **Zero In-Product AI** | No LLM, ML, or predictive health scoring inside the app or backend. All alerts, priority rankings (`P1`/`P2`), 3-elder cap, and danger-sign triggers are deterministic rules. | Server and Flutter domain logic |
| **Pilot Area & Synthetic Data** | Single simulated Posyandu Lansia area (**Posyandu Melati, Kelurahan Gedongkiwo, Kemantren Mantrijeron, Yogyakarta City**). 100% privacy-safe synthetic profiles (18 elders, 5 Caregivers (3 family, 2 neighbors), 2 cadres, 1 simulated Puskesmas nurse). | Seed scripts & Documentation |
| **Simulated Puskesmas Scope** | Puskesmas Nurse workflow runs strictly on synthetic accounts with explicit UI disclosure (`SIMULATED V1 WORKFLOW — No Live Puskesmas API`). | UI Badges, README, Deck |
| **Emergency Channel Scope** | Open `tel:119` or WhatsApp (`wa.me`) for a saved contact via `url_launcher`. No unverified service numbers. Does NOT imply ambulance API integration or guaranteed ETA. | Client Intent Layer & UI Disclaimer |
| **Volunteer Workload Cap** | Strictly **maximum 3 active assigned elders** per Verified Volunteer Neighbor. | Firestore Transaction & Security Rules |
| **Privacy & Data Minimization** | No NIK (National ID) on `emergency_cards/current`. Generic push notification payload only (no elder name/symptom on lock screen). | Firestore Schema, Security Rules & FCM Payload |

---

## 3. User Roles & Permission Matrix (RBAC)

**Three product roles**. Only Kader can register in the regular cloud application. A Kader can create a new empty Posyandu or join an existing one using a phone-bound invitation from its owner. Each Kader manages Caregivers and one designated Puskesmas contact within that Posyandu. Both roles sign in using the registered number and provide their own consent. The server grants permissions. There is no role picker or elder login. The emulator retains synthetic accounts and simulated referrals. The previous cloud pilot has been cleared.

| Role / subtype | System Claim | Primary Responsibilities | Allowed Actions | Explicit Restrictions |
| :--- | :--- | :--- | :--- | :--- |
| **Caregiver · family** | `family` | Primary family member caring for 1+ linked elders at home or remotely. | • View linked elders<br>• Submit Daily Check (1/day/elder)<br>• Edit caregiver-reported fields on `emergency_cards/current`<br>• Submit & track Complaints<br>• View Danger Signs, offline 7-Day Emergency Card & launch PSC 119 | • Cannot read unlinked elders<br>• Cannot edit `seven_day_summary` (system-derived)<br>• Cannot verify volunteers or claim missed-check alerts |
| **Caregiver · verified neighbor** | `neighbor` | Cadre-verified local resident helping monitor up to **3 lone elders**. | • View verification status<br>• Accept/decline `volunteer_invitations` (if `assigned_elder_count < 3`)<br>• Submit Daily Check for assigned elders<br>• Submit Complaints for assigned elders<br>• Read `emergency_cards/current` & visit address for assigned elders<br>• Launch PSC 119 | • Hard cap: max 3 active elders<br>• **Read-only** on `emergency_cards/current` (cannot edit clinical/medication fields)<br>• Cannot see NIK<br>• Cannot claim/resolve missed-check alerts |
| **Kader / Posyandu** | `cadre` | Local Posyandu coordinator managing elders, volunteers, triage, and referrals. | • Register elders and Caregivers, manage links and coordination records in own `posyandu_id`<br>• Verify/approve pending volunteers & send `volunteer_invitations`<br>• View **Missed-Check Alert Queue** (P1 Lone Elders first)<br>• **Claim (`Acknowledge`) & execute Closed-Loop Follow-Up** on Missed-Check Alerts<br>• Manage **Complaint Queue**, log home visits/follow-up notes, & refer to Simulated Nurse | • **Cannot edit** clinical/caregiver-reported fields in `emergency_cards/current`<br>• Cannot modify system push delivery fields on `alerts` (`push_status`, `push_attempts`, `triggered_at`) |
| **Puskesmas** | `puskesmas` (pilot uses `nurse_simulated`) | Staff coordinating assigned referrals. | Read assigned referrals, scoped seven-day history and the relevant snapshot while active. Send a coordination note. | No general elder directory, unrelated referrals, closure or registration powers. Show the simulation badge only in test builds. |

---

## 4. Core Functional Specifications & Acceptance Criteria

### F1. Cadre registration, sign-in and personal consent

1. **Kader sign-up** requires name, phone, consent and either a new Posyandu name and location or a one-time invitation. The owner can invite another Kader by phone for 24 hours. The dashboard accepts a Caregiver or one Puskesmas contact with a unique number. A family requires a relationship and link. Neighbors follow F6. Managed accounts start at `pending_activation`.
2. **Authentication** uses Firebase Phone Auth. Real SMS requires billing. Pilot numbers use configured codes. A correct OTP establishes phone ownership. Never grant access from a name or phone alone. Show account help for unregistered users, allow retry and offer a number change.
3. **Activate:** show the registered profile and privacy notice. Only the signed-in person can confirm and accept. Store `consent_accepted_at` on the server. Incorrect profile or declined consent blocks elder data and offers cadre assistance.
4. **Routing** checks account status, claim, area and links. Open the Caregiver home, Kader dashboard or assigned Puskesmas inbox. A pending neighbor sees verification status only. Pausing access blocks subsequent API requests. Restoring access must preserve the original consent requirement.

**Acceptance criteria**

- `AC1.1` — Verify that only Kader can sign up, duplicate Posyandu names remain isolated, invitations require the intended phone and managed accounts cannot select a privilege. Keep synthetic shortcuts and simulation labels out of the regular client.
- `AC1.2`: No dashboard or elder data without personal consent. A cadre cannot accept on another person's behalf. Reject missing, disabled or mismatched profiles.
- `AC1.3`: Sign-out, expiry or loss of authorization blocks protected views immediately. Stop listeners, isolate pending data by user and clear private caches before another account can view them.
- `AC1.4`: A cadre cannot create another cadre or Puskesmas account, link outside the service area, edit family-reported health fields or bypass neighbor verification.

### F2. Daily Check Workflow (< 30 Seconds)
- **Description:** Fast, 3-item visual check-in completed by `family` or `neighbor` once per `Asia/Jakarta` calendar day (`YYYY-MM-DD`).
- **Exact 3 Questions (Verified from `SigapLansia.fig`):**
  1. **Medication:** *"Taken today's medicine?"* -> `Yes, taken` (`true`) | `Not yet` (`false`)
  2. **Nutrition:** *"Eaten well today?"* -> `Yes, ate well` (`ate_well`) | `Not eating` (`not_eating`)
  3. **Daily Condition:** *"Condition as usual today?"* -> `Yes, as usual` (`normal`) | `Has complaint` (`has_complaint`)
- **Deterministic Flagging Rule:**
  - `flag_level = 'normal'` if `medication_taken == true && nutrition_status == 'ate_well' && daily_condition == 'normal'`.
  - `flag_level = 'attention'` if any single item is negative (`Not yet` / `Not eating` / `Has complaint`).
- **UI Guardrail:** Permanent footer disclaimer on form: *"Daily checks record observations, not a medical diagnosis. Completed entries do not guarantee all-day safety."*
- **Post-Submission Flow:**
  - Document saved deterministically at `daily_checks/{elder_id}_{date_key}` (idempotent 1 log per day).
  - Server trigger (`onDailyCheckWrite`) automatically updates derived `seven_day_summary` on `elders/{elder_id}/emergency_cards/current`.
  - If `daily_condition == 'has_complaint'`, Confirmation screen displays a primary CTA: **"Report Complaint to Cadre"** (pre-linking the elder).
- **Acceptance Criteria:**
  - `AC2.1`: End-to-end completion from Home Dashboard to "Daily Check Saved" takes **< 30 seconds** (max 5 taps).
  - `AC2.2`: Submitting a second check for the same elder on the same `Asia/Jakarta` date prevents duplicate document creation cleanly without crashing.
  - `AC2.3`: A local save displays “Waiting to sync” until server confirmation. Revalidate the original WIB date and current link on reconnect. Show duplicate or expired-form conflicts without overwriting records or moving an observation to another day.
  - `AC2.4`: No preselected answers. Show author, time, three answers and sync state. Negative answers flag attention, never create a complaint automatically. Offer a prefilled report when the user selects `Has complaint`. Show all seven dates, including missing days.

### F3. Automated 16:00 WIB Missed-Check Detection & Closed-Loop Cadre Follow-Up *(Judge 1 Resolution — Centerpiece Feature)*

#### 3A. Detection & Alert Generation (Server-Side Deterministic Engine)
- **Scheduled Jobs:**
  - **Job 1 (`08:30 WIB`):** Optional morning reminder push to caregivers/volunteers of active elders without a log yet.
  - **Job 2 (`16:00 WIB`):** Daily sweep iterates all active elders in `elders` where `daily_checks/{elder_id}_{date_key}` does not exist. Atomically creates `alerts/{elder_id}_{date_key}_missed` if absent:
    - `priority_rank`: `'P1'` if `elder.lives_alone == true`, else `'P2'`.
    - `status`: `'open'`.
    - `push_status`: `'pending'`, `push_attempts: 0`, `expires_at: EOD_WIB` (`23:59:59 Asia/Jakarta`).
  - **Job 3 (`Every 5 min`):** Retry sweep for alerts with `push_status IN ('pending', 'sending')`:
    - Marks `'expired'` if `NOW >= expires_at` (retaining the Firestore alert for in-app cadre triage).
    - Atomic claim transaction: if `push_attempts >= 3` -> sets `'failed'` (strictly no 4th send); else claims `'sending'` with lease (`claim_expires_at = NOW + 120s`) and increments `push_attempts`.
    - Dispatches generic FCM push (zero PHI/elder name on lock screen). Sets `'accepted'` on broker receipt (noting accepted != device delivery). Retries transient errors with bounded exponential backoff + jitter + `Retry-After`.
- **Secured Live-Demo Trigger:** Because Final Day pitching occurs between **08:30–12:10 WIB**, an authenticated Callable Function **`triggerDemoMissedCheckSweep`** (restricted to `cadre` role in demo mode) executes the **exact same deterministic `runMissedCheckSweep()` engine** on demand—using the isolated synthetic dataset. Check caller permissions in the function and test client read rules separately.

#### 3B. Closed-Loop Cadre Follow-Up State Machine (New UI + Backend Transaction)
Every missed-check alert follows a strict, auditable state machine:

~~~text
[16:00 WIB Sweep / Demo Trigger]
               │
               ▼
         status: "open"  (Priority P1 Lone Elder sorted first)
               │
   (Cadre taps "Acknowledge & Follow Up" — Firestore Transaction)
               │
               ▼
      status: "acknowledged"  (Records acknowledged_by_uid, acknowledged_at)
               │
   (Cadre contacts/visits elder, logs method & observation notes, selects outcome)
               │
     ┌─────────┼──────────────────────────────┐
     ▼         ▼                              ▼
"resolved_safe"   "escalated_to_complaint"    "emergency_triggered"
     │                 │                              │
     │         (Atomic Transaction:                   │
     │          updates alert + auto-creates          │
     │          linked doc in complaints/{id}         │
     │          with source_alert_id)                 │
     ▼                 ▼                              ▼
Close alert      Appears immediately in         Opens 7-Day Emergency
only; no new     Cadre Complaint Queue          Card + Direct PSC 119
Daily Check      (ready for referral)           Shortcut (tel:119)
~~~

- **Required Follow-Up Form Fields (When Alert is `acknowledged`):**
  1. **Follow-Up Method (Required):** `Phone Call` (`phone_call`) | `Home Visit` (`home_visit`) | `Volunteer Neighbor Check` (`neighbor_check`).
  2. **Observation Notes (Required, min 10 chars):** Factual non-diagnostic observation.
  3. **Resolution Outcome (Required — 3 Explicit Actions):**
     - **Condition Safe (`resolved_safe`):** Marks `resolved: true`, sets `resolved_at: SERVER_TIMESTAMP`. Never infer a normal Daily Check from an alert outcome. Only a linked Caregiver can submit all three answers.
     - **Elder Unwell — Escalate to Complaint Queue (`escalated_to_complaint`):** Atomically marks `resolved: true`, sets `resolution_outcome: 'escalated_to_complaint'`, creates `complaints/{new_id}` linked via `source_alert_id`, and navigates to the new Complaint detail screen.
     - **Emergency Help requested (`emergency_triggered`):** Atomically logs `emergency_triggered_at`, marks `resolved: true`, sets `resolution_outcome: 'emergency_triggered'`, and immediately launches the elder's **7-Day Emergency Card + PSC 119 Call Modal**.
- **Unreachable:** record the attempt and leave `acknowledged` with the same owner for follow-up. It is not a fourth terminal state. A late Daily Check updates history without closing or deleting the alert.
- **Emergency access:** open help immediately, including while offline. The server must validate and record the outcome before the alert is shown as closed. A failed save must not block contacts.
- **SLA Audit Display:** Each alert card and elder timeline displays `Triggered At`, `Acknowledged At (+X min)`, and `Resolved At (+Y min)` plus handling cadre name.
- **Acceptance Criteria:**
  - `AC3.1`: Lone elders (`lives_alone == true`) appear pinned at top of Cadre Missed-Check Queue with high-contrast **`P1 • LONE ELDER`** badge.
  - `AC3.2`: Concurrent `Acknowledge` attempts by 2 cadres result in exactly 1 success and 1 clean conflict message (*"Already claimed by Cadre [Name]"*).
  - `AC3.3`: Choosing `escalated_to_complaint` creates a linked `complaints` document in the same atomic transaction; zero orphaned alerts or duplicate complaints.
  - `AC3.4`: Choosing `emergency_triggered` opens the Emergency Assistance modal in < 1 second with pre-populated 7-Day Card and `tel:119`.
  - `AC3.5`: Cadre cannot close/resolve an alert without first acknowledging it and entering a follow-up method + observation note.

### F4. Complaint Queue & Simulated Puskesmas Nurse Referral
- **Description:** Structured non-urgent symptom tracking from a linked Caregiver (or a cadre escalating a missed-check alert) -> Cadre -> Simulated Puskesmas Nurse.
- **Exact Quick-Select Complaint Categories (Verified from `SigapLansia.fig`):**
  `Not eating` | `Cough or cold` | `Dizziness` | `Insomnia` | `Fever` | `Other` + **Onset Time** (required) + **Additional Notes** (optional).
- **Exact 6 Status States (Verified from Proposal Section 3.3):**
  1. `submitted` (*Submitted*)
  2. `pending_review` (*Pending Review*)
  3. `follow_up` (*Follow-Up*)
  4. `referred_to_nurse` (*Referred to Nurse*)
  5. `puskesmas_reply` (*Puskesmas Reply*)
  6. `resolved` (*Resolved*)
- **Transitions:** `submitted → pending_review → follow_up → resolved`. When a referral is needed, insert `referred_to_nurse → puskesmas_reply` before resolution. The cadre records the final outcome. A reply alone never closes a report. Keep prior events, authors and timestamps visible to authorized users.
- **Mandatory Non-Diagnostic & Simulation Banner:** Nurse screens and nurse replies on Caregiver/Cadre screens must show: **`SIMULATED V1 WORKFLOW — Coordination Triage Note (Not a Medical Diagnosis)`**.
- **Acceptance Criteria:**
  - `AC4.1`: A linked Caregiver can submit a complaint with pre-selected symptoms and track live status timeline updates in real time.
  - `AC4.2`: A cadre records `Follow-Up` / `Home Visit` notes and may click `Refer to Puskesmas Nurse`, bundling the reason, seven dated entries (including missed days), relevant allergies, medications and observed facts for the assigned recipient only.
  - `AC4.3`: Simulated Nurse sees referred complaints immediately, views 7-day log + medications + allergies, and submits non-diagnostic coordination notes (`puskesmas_reply`) which sync back to Cadre & Caregiver timelines live.

- `AC4.4`: A failed submission or reply preserves the draft. Retrying must not duplicate the report or reply. No treatment instructions or prescriptions in examples or responses.

### F5. Emergency Support, Danger Signs & Offline 7-Day Emergency Card (< 1 Minute)
- **Description:** Direct offline-capable bypass for acute crises. Skips Cadre Queue and cloud server dependency.
- **Exact 6 Non-Diagnostic Danger Signs (Verified from `SigapLansia.fig` & seeded in `danger_signs_ref`):**
  1. `DS01`: Facial drooping or slurred speech (*Wajah merot atau bicara pelo*)
  2. `DS02`: Severe shortness of breath (*Sesak napas berat*)
  3. `DS03`: Chest pain or pressure (*Nyeri atau rasa tertekan di dada*)
  4. `DS04`: Unconsciousness or fainting (*Penurunan kesadaran atau pingsan*)
  5. `DS05`: Fall or head injury (*Jatuh atau cedera kepala*)
  6. `DS06`: Sudden seizure (*Kejang mendadak*)
- **Offline 7-Day Emergency Card (`elders/{elder_id}/emergency_cards/current`):**
  - Displays on a single high-contrast handover screen: Elder Name, Age, Gender, Blood Type (with `verification_status`), Main Conditions, **Allergies (highlighted red banner)**, Active Medications, System-Derived 7-Day Check History Strip (M–S color dots), Home Address + Google Maps one-tap link, and Assigned Care Contacts (Cadre & Simulated Nurse).
  - **Explicitly excludes NIK.**
  - Cached locally via Firestore Offline Persistence + dedicated local JSON snapshot (`shared_preferences`).
- **Direct PSC 119 Actions:**
  - Primary CTA: **Call PSC 119 (`tel:119`)** via `url_launcher` (works offline on cellular voice).
  - Secondary CTA: WhatsApp to a saved family contact or a verified service contact only. Offer a reviewable handover draft; never send automatically.
  - Make Maps and contact fallback actions explicit. Opening the dialer is not proof of a call, dispatch or arrival. Voice calls need service and WhatsApp needs internet.
- **Acceptance Criteria:**
  - `AC5.1`: Reach the dialer or WhatsApp handoff in **< 60 seconds** without waiting for the cloud. Test up to handoff only.
  - `AC5.2`: A previously synced card shows its update time and **"Offline Mode — Showing Cached Summary"** without internet. No cached card: state that clearly and keep direct help accessible.
  - `AC5.3`: Only linked family can edit reported information. Neighbor and cadre views are read-only. Show blood type provenance, never claim clinical verification of synthetic data.

### F6. Neighbor verification, invitation and capacity

The cadre registers a neighbor under F1, verifies identity and community relationship and sends an invitation. The invitee sees only the invitation summary (inviter, elder display name, area, duties, current load) after activation. No full record is shared until acceptance.

- `AC6.1`: Block sending to unverified neighbors. Accept or decline only a pending invitation addressed to the current eligible neighbor.
- `AC6.2`: Accept via `respondVolunteerInvitation`. Check eligibility, current links and `assigned_elder_count < 3` atomically. At 3/3, show capacity reached. Concurrent attempts cannot create a fourth link.
- `AC6.3`: Declining does not undo verification. Revoking a link removes access and releases its slot exactly once. An invitation alone never grants access to a card or history.

### F7. Elder Profile & Home Visit Routing (Cadre & Caregiver)
- Kader register synthetic seniors using name, birth date, gender, address, location and living arrangement. The API derives age and keeps the full birth date private to Kader. Existing records with only an age remain editable. Kader manage links and cannot submit Daily Checks. **Open Maps** uses a saved pin when available or searches for the address and location after a tap.

### F8. Demo Reset & Judge Audit Controls (Local Emulator Only)
- Authenticated **Demo Control Drawer** (cadre demo account when `DEMO_MODE=true`):
  1. **"Run 16:00 WIB Missed-Check Sweep Now"** -> invokes real Cloud Function `triggerDemoMissedCheckSweep`.
  2. **"Reset Synthetic Gedongkiwo Demo State"** -> invokes Cloud Function `resetDemoSeed`.

---

## 5. Known Limitations (Honest Disclosure for `README.md` & Pitch Deck)

1. **Synthetic Pilot Dataset Only:** The V1 target uses 18 synthetic profiles modeling Kelurahan Gedongkiwo, Yogyakarta; no real patient PII/PHI is processed until formal local authorization.
2. **Simulated Puskesmas Referral:** Nurse referral and triage responses operate on a synthetic nurse account; live integration with Kemenkes **ASIK / SATUSEHAT** is planned post-V1 under official API standards.
3. **Reported Check-In, Not Continuous Telemetry:** A completed Daily Check confirms caregiver/volunteer observation at submission time only—not 24/7 biometric or fall-sensor monitoring.
4. **FCM Delivery Semantics:** `push_status = 'accepted'` confirms Firebase Messaging broker receipt only, not guaranteed handset wake-up on aggressive battery-saving Android OEMs; Firestore `alerts` remains the authoritative in-app source of truth.
5. **Offline Cache Security Boundary:** Local offline persistence enables zero-signal viewing of the 7-Day Emergency Card but cannot guarantee remote wipe while a device remains offline; device screen-lock and zero-NIK storage mitigate exposure.
6. **Ministry of Health Danger-Sign Catalog Review:** The 6 V1 danger signs use standard emergency red-flag phrasing and require formal local clinician sign-off before real community deployment.
