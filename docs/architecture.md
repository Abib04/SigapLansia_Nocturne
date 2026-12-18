# System Architecture & Technical Blueprint — SigapLansia (Final V1)

- **Status (12 December 2026):** Target contract for [F1–F8](prd.md), not deployed infrastructure. The [local Android baseline](../app/README.md) uses Riverpod, a synthetic account picker and local preferences. See [delivery evidence](DEVELOPMENT_LOG.md) before claiming a feature works.
- **Deployment profiles, 16 December 2026** · The earlier pilot profiles and fictional numbers were removed. Firebase currently uses Spark. The cloud registration build uses the same TypeScript API, WIB scheduler and Firebase services with distinct Posyandu memberships. Sending actual SMS requires the Blaze plan. The emulator retains Cloud Functions. See the [VPS runbook](VPS.md) and [log](DEVELOPMENT_LOG.md) for rollout status.
- **Targets:** Android Release APK (Primary Live Demo via physical handset + USB `scrcpy`) & Flutter Web on Firebase Hosting (planned fallback)
- **Timezone Authority:** `Asia/Jakarta` (WIB, UTC+7) enforced server-side for all `date_key` and `EOD_WIB` calculations
- **Synchronized With:** `docs/prd.md`, `docs/design_system.md`, `docs/judging_checklist.md`, and `docs/agents.md`

---

## 1. High-Level System Architecture

~~~text
┌────────────────────────────────────────────────────────────────────────────┐
│                   CLIENT LAYER (FLUTTER: ANDROID + WEB)                    │
│  Riverpod State Mgmt │ GoRouter RBAC Guard │ Material 3 (Poppins Light UI) │
│  ┌─────────────────────┐  ┌─────────────────────┐  ┌────────────────────┐  │
│  │ Three role shells   │  │ Offline Persistence │  │ Native Intent      │  │
│  │ Caregiver / Cadre / │  │ Daily outbox +      │  │ Bridge             │  │
│  │ Puskesmas (sim.)    │  │ Local 7-Day Card    │  │ url_launcher       │  │
│  └──────────┬──────────┘  └──────────┬──────────┘  └─────────┬──────────┘  │
└─────────────┼────────────────────────┼───────────────────────┼─────────────┘
              │ Auth + HTTPS API       │                       │ Device apps
              ▼                        │                       ▼ (Zero SDK Fees)
┌──────────────────────────────────────┴──────┐   ┌──────────────────────────┐
│             UBUNTU VPS + FIREBASE           │   │   ON-DEVICE CHANNELS     │
│  • Firebase Auth and server-issued claims   │   │ • tel:119 (open dialer)  │
│  • Cloud Firestore via Firebase Admin       │   │ • WhatsApp (wa.me)       │
│  • Direct client access denied              │   │ • Google Maps (geo:/URL) │
│  • Node.js API and scheduler (TypeScript)   │   └──────────────────────────┘
│    - Job 1 (08:30 WIB): Morning Reminder    │
│    - Job 2 (16:00 WIB): Missed-Check Sweep  │
│    - Job 3 (Every 5m):  FCM Retry & Lease   │
│    - Transactional daily check and summary  │
│    - Sessions, alerts and coordination      │
│    - Operator-only test account setup       │
│  • FCM (Generic Push — Zero Lock-Screen PHI)│
└─────────────────────────────────────────────┘
~~~

---

### 1.1 Identity and routing contract (F1, F6, F7)

| Product role | Server claim | Route after verification and personal consent | Access boundary |
| --- | --- | --- | --- |
| Caregiver · family | `family` | Caregiver home (07) | Active family link. May maintain family-reported fields only. |
| Caregiver · neighbor | `neighbor` | Verification (22), invitations (23) or Caregiver home (24) | Verified and accepted links only; up to three active elders. Card is read-only. |
| Kader / Posyandu | `cadre` | Cadre overview (25) | Own Posyandu only. Registers seniors, Caregivers and one Puskesmas contact. Manages member access. No Daily Check or health edits. |
| Puskesmas | `puskesmas` in regular cloud accounts, `nurse_simulated` for pilot fixtures | Assigned referrals (39) | Only assigned referrals and their permitted snapshots. May reply, never resolve. |

Four role values per environment serve **three product roles**. The current local enum names
`caregiver`, `volunteer`, `cadre` and `nurse` map to these rows in order. Do not
expose an account picker or allow the client to set a claim in the target app.

1. On the regular cloud build, only a Kader can sign up. The server requires a recent verified phone session and personal consent. A Kader creates a new empty Posyandu or joins by invitation. The Kader registers a family member or neighbor via `registerCaregiver` and one designated Puskesmas contact via `registerClinic`. Normalize phones to E.164. Reject duplicate identities without revealing another site's records. Pilot identities remain operator-provisioned.
2. The trusted service binds the Auth UID to a matching profile and custom claim. Auth and Firestore do not share a transaction: use retry-safe provisioning, leave incomplete accounts blocked and reconcile before enabling activation. A new Auth session alone grants no access.
3. A returning user must still pass session, profile, claim, consent and assignment checks. A Caregiver or Puskesmas contact verifies their registered `+62` number, confirms their profile and calls `activateMyAccount`. A missing profile opens account help. A mismatch must never default to `family`.
4. Route by verified claim, never by a URL parameter. Reject direct links outside the account's scope. Without links show the empty state, not a global list. Refresh claims after valid changes. Stop listeners, drop private views and partition or clear pending writes and cached cards by UID on logout, link removal or account change.
5. Use the [screen map](design_system.md) for route IDs. The exported Stitch HTML links are not a routing table.

### 1.2 Cloud registration and Posyandu boundaries

- [Enrollment](../functions/src/vps/enrollment.ts) creates a unique `posyandus/{id}`
  with name, locality and owner UID. A matching name grants no access. Membership
  is limited to one Posyandu per phone. The server sets `role` and `posyandu_id`
  custom claims. The app refreshes the ID token before loading the profile.
- The owner can issue a one-time invitation for one phone. Only a hash of
  the number and invitation code identifies the invitation document. A
  transaction checks phone, expiry (24 hours), creator and prior use.
- [HTTP verification](../functions/src/vps/http.ts) binds the verified
  Posyandu claim to the asynchronous request. Every authorized read or write
  checks the profile against that context. The scheduler runs in each
  Posyandu separately. Older pilot tokens without site claims cannot open a new site. The old pilot profiles have been removed.
- `setManagedAccess` pauses or restores a Caregiver or the site's Puskesmas
  contact. Restoring an unconfirmed profile keeps it pending. Paused users
  cannot refresh or submit changes. Offline caches can persist until the
  next connection. The designated contact must consent before referral.
- Keep [the VPS rules](../deploy/firestore.vps.rules) closed for all clients.
  The earlier single-area rules, test fixtures and simulated referral examples
  below describe the emulator or pilot. Public enrolment is not enabled there.

## 2. Adaptive SDK & Dependency Strategy (`pubspec.yaml` Blueprint)

> Check local Flutter, Dart, Node and Firebase CLI versions before changing dependencies. The current [manifest](../app/pubspec.yaml) requires Dart `^3.12.2`. Respect the lockfile. The following list describes target dependencies, not installed packages.

### Core Flutter Packages (Aligned with Proposal Section 7.1)
- **Firebase:** `firebase_core`, `firebase_auth`, `cloud_firestore`, `cloud_functions`, `firebase_messaging`
- **State Management & Routing:** `flutter_riverpod`, `go_router`
- **Native Intents & Offline Fallback:** `url_launcher`, `shared_preferences`, `connectivity_plus`
- **Formatting & Typography:** `intl`, `google_fonts` (bundle `Poppins` font files locally in `assets/fonts/` so offline mode never falls back to system fonts)
- **Dev & Testing:** `flutter_test`, `flutter_lints`, `fake_cloud_firestore` (or Firebase Local Emulator Suite)

### Shared TypeScript backend (`functions/package.json`)
- **Runtime:** A supported Node.js runtime selected during setup, TypeScript (strict mode)
- **Packages:** `firebase-admin`, `firebase-functions` (v2), `luxon` (deterministic `Asia/Jakarta` calendar date & EOD calculation without host timezone drift)

---

## 3. Target structure (extend the existing app, do not create a second Flutter root)

~~~text
SigapLansia_Nocturne/
├── docs/
│   ├── prd.md
│   ├── architecture.md
│   ├── design_system.md
│   ├── judging_checklist.md
│   ├── agents.md
│   ├── DEVELOPMENT_LOG.md
│   └── uat_report.md                 # Planned for measured tests
├── README.md
├── firebase.json
├── firestore.rules
├── firestore.indexes.json
├── functions/
│   ├── src/
│   │   ├── index.ts
│   │   ├── config/timezone.ts            # Asia/Jakarta date_key & EOD_WIB helpers
│   │   ├── domain/
│   │   │   ├── missedCheckEngine.ts      # Pure deterministic sweep logic (unit-testable)
│   │   │   ├── fcmRetryEngine.ts         # Lease + max-3-attempts + backoff logic
│   │   │   └── sevenDaySummary.ts        # Derives 7-day strip from daily_checks
│   │   ├── jobs/
│   │   │   ├── morningReminderJob.ts     # Job 1: 08:30 WIB
│   │   │   ├── missedCheckSweepJob.ts    # Job 2: 16:00 WIB
│   │   │   └── fcmRetrySweepJob.ts       # Job 3: Every 5 min
│   │   ├── triggers/
│   │   │   └── onDailyCheckWrite.ts      # Keeps emergency_cards/current.seven_day_summary synced
│   │   ├── callables/
│   │   │   ├── accounts.ts             # Cadre provisioning, consent and link changes
│   │   │   ├── dailyChecks.ts          # Validate linked Caregiver and WIB date
│   │   │   ├── complaints.ts           # Follow-up, referral, reply and closure
│   │   │   ├── alertFollowUp.ts          # acknowledgeMissedAlert & resolveMissedAlert (atomic escalation)
│   │   │   ├── volunteerCap.ts           # verifyVolunteer & respondVolunteerInvitation (3-elder cap)
│   │   │   └── demoControls.ts           # triggerDemoMissedCheckSweep & resetDemoSeed
│   │   └── seed/
│   │       └── gedongkiwoSeedData.ts     # 18 elders, 3 roles, 4 claims, 6 signs
│   └── test/
│       ├── missedCheckEngine.test.ts
│       ├── fcmRetryEngine.test.ts
│       └── firestoreRules.test.ts
└── app/lib/
    ├── main.dart
    └── src/
        ├── app.dart
        ├── config/app_config.dart        # Flavor/demo flags (no secrets!)
        ├── router/app_router.dart        # GoRouter + RBAC route guards
        ├── theme/
        │   ├── app_colors.dart           # Approved design_system.md tokens
        │   ├── app_typography.dart       # Poppins scale
        │   └── app_theme.dart            # Light Mode High-Contrast default
        ├── data/                          # Repository adapters and demo data
        ├── domain/                        # Models and WIB rules
        ├── state/                         # Riverpod providers
        ├── core/
        │   ├── constants/
        │   ├── services/
        │   │   ├── native_intent_service.dart    # tel:119, wa.me, Google Maps URL
        │   │   ├── offline_card_cache.dart       # SharedPreferences JSON fallback
        │   │   └── connectivity_provider.dart
        │   ├── utils/jakarta_date.dart
        │   └── widgets/
        │       ├── non_diagnostic_banner.dart
        │       ├── simulated_workflow_badge.dart
        │       ├── offline_status_banner.dart
        │       └── accessible_action_button.dart # Enforces >= 48dp touch target
        └── features/
            ├── auth/                         # +62 OTP Login, Consent, Demo Quick-Fill
            ├── elders/                       # Elder list, detail, register, 7-day logs
            ├── daily_check/                  # 3-question visual check-in + confirmation
            ├── missed_alerts/                # [NEW — JUDGE 1] Alert Queue, Acknowledge & Follow-Up Sheet
            ├── complaints/                   # Submit complaint, Queue, 6-state timeline, Follow-Up/Visit
            ├── emergency/                    # 6 Danger Signs, Emergency Assistance, Offline 7-Day Card
            ├── volunteers/                   # Cadre verification, invitations, 3-elder cap
            └── nurse_portal/                 # Assigned simulated referrals and replies
~~~

---

## 4. Complete Firestore Data Model (7 Top-Level Collections + 1 Subcollection)

### 4.1 `users/{uid}`
| Field | Type | Required | Description |
| :--- | :--- | :---: | :--- |
| `uid` | `string` | Yes | Matches Firebase Auth UID |
| `name` | `string` | Yes | Display name |
| `phone` | `string` | Yes | E.164 `+62...` synthetic test phone |
| `role` | `string` | Yes | `'family' \| 'neighbor' \| 'cadre' \| 'nurse_simulated'` (mirrors Auth Custom Claim; read-only for clients) |
| `posyandu_id` | `string` | Yes | `'posyandu_melati_gedongkiwo'` in V1 |
| `account_status` | `string` | Yes | `pending_activation`, `active` or `disabled`; server only |
| `created_by_uid` | `string` | Yes | Authorized provisioning actor, never the invitee |
| `verification_status` | `string` | Yes | `'verified' \| 'pending' \| 'rejected'` (applies to `neighbor`; `'verified'` for others) |
| `verified_by` | `string \| null` | No | Cadre UID who approved volunteer |
| `consent_accepted_at` | `timestamp \| null` | No | Server timestamp when privacy consent accepted |
| `fcm_token` | `string \| null` | No | Private device token, server-managed via authenticated registration |
| `assigned_elder_count` | `int` | Yes | Active count for `neighbor` (`0..3`, server-maintained only) |
| `created_at` | `timestamp` | Yes | Server timestamp |

### 4.2 `elders/{elder_id}` (Coordination Metadata Only — No Clinical Card Fields)
| Field | Type | Required | Description |
| :--- | :--- | :---: | :--- |
| `elder_id` | `string` | Yes | Document ID (e.g., `eld_001`) |
| `full_name` | `string` | Yes | Synthetic elder full name |
| `age` | `int` | Yes | Completed years at registration or last edit. For date-based records the API recalculates the age on the WIB calendar when serving a session or making a referral. |
| `has_birth_date` | `bool` | No | If set, `elders/{elderId}/registration/private` holds `birth_date` in YYYY-MM-DD format. Only the authorized Kader receives this field through the API. The offline card excludes the date. |
| `gender` | `string` | Yes | `'female' \| 'male'` |
| `address` | `string` | Yes | Synthetic street/RT/RW in Kelurahan Gedongkiwo |
| `lat_lng` | `geopoint` | No | Retained for existing pins. Address or location changes in build 12 invalidate the old pin. |
| `location` | `string` | For entries without a pin | Locality for a Google Maps search together with the street address. |
| `posyandu_id` | `string` | Yes | `'posyandu_melati_gedongkiwo'` |
| `active` | `bool` | Yes | `true` = included in 16:00 WIB sweep |
| `lives_alone` | `bool` | Yes | `true` = triggers **`P1`** alert priority |
| `assigned_caregiver_uid` | `string \| null` | No | Linked `family` UID |
| `family_relationship` | `string \| null` | No | Cadre-recorded relationship for the linked family account |
| `assigned_volunteer_uid` | `string \| null` | No | Linked verified `neighbor` UID |
| `assigned_cadre_uid` | `string` | Yes | Responsible `cadre` UID |
| `last_check_date_key` | `string \| null` | No | Denormalized `'YYYY-MM-DD'` (`Asia/Jakarta`) for fast Cadre dashboard filter |
| `last_check_flag` | `string \| null` | No | `'normal' \| 'attention' \| null` |
| `updated_at` | `timestamp` | Yes | Server timestamp |

### 4.3 `elders/{elder_id}/emergency_cards/current` *(Subcollection — Strict Field Isolation, Zero NIK)*
| Field | Type | Required | Description |
| :--- | :--- | :---: | :--- |
| `blood_type` | `string` | Yes | e.g., `'O+'`, `'Unknown'` |
| `weight_kg` | `number \| null` | No | Optional weight |
| `data_source` | `string` | Yes | `'caregiver_reported' \| 'synthetic_seed'`; never a claim of clinical verification |
| `verification_status` | `string` | Yes | `'unverified_caregiver_input' \| 'verified_v1_synthetic'` |
| `medications` | `array<map>` | Yes | `[{ name, dosage, schedule }]` |
| `allergies` | `array<string>` | Yes | e.g., `['Penicillin', 'Shellfish']` |
| `conditions` | `array<string>` | Yes | e.g., `['Hypertension', 'Mild Osteoarthritis']` |
| `care_contacts` | `array<map>` | Yes | `[{ role, name, phone, label }]` (Family, Cadre, Simulated Nurse) |
| `seven_day_summary` | `array<map>` | Yes | **Server-derived ONLY** from `daily_checks`: last 7 `Asia/Jakarta` days `[{ date_key, day_label, status: 'normal'\|'attention'\|'missed' }]` |
| `updated_at` | `timestamp` | Yes | Server timestamp |

### 4.4 `daily_checks/{elder_id}_{date_key}` *(Deterministic Composite ID)*
| Field | Type | Required | Description |
| :--- | :--- | :---: | :--- |
| `elder_id` | `string` | Yes | Target elder ID |
| `posyandu_id` | `string` | Yes | Denormalized for Cadre query rules |
| `submitted_by_uid` | `string` | Yes | UID of the linked family or verified neighbor; no cadre substitution |
| `submitted_by_role` | `string` | Yes | `family` or `neighbor` from server-validated identity |
| `date_key` | `string` | Yes | `'YYYY-MM-DD'` in `Asia/Jakarta` |
| `medication_taken` | `bool` | Yes | Q1: `true` (*Yes, taken*) / `false` (*Not yet*) |
| `nutrition_status` | `string` | Yes | Q2: `'ate_well'` / `'not_eating'` |
| `daily_condition` | `string` | Yes | Q3: `'normal'` / `'has_complaint'` |
| `flag_level` | `string` | Yes | Deterministic: `'normal' \| 'attention'` |
| `notes` | `string \| null` | No | Optional brief observation |
| `created_at` | `timestamp` | Yes | Server timestamp |

### 4.5 `alerts/{elder_id}_{date_key}_missed` *(Extended for Judge 1 Closed-Loop Resolution)*
| Field | Type | Required | Owner / Mutability | Description |
| :--- | :--- | :---: | :--- | :--- |
| `elder_id` | `string` | Yes | Server only | Elder who missed 16:00 WIB check |
| `elder_name` | `string` | Yes | Server only | Denormalized for in-app queue display *(never sent in FCM push!)* |
| `lives_alone` | `bool` | Yes | Server only | Denormalized for P1 badge & sort |
| `posyandu_id` | `string` | Yes | Server only | `'posyandu_melati_gedongkiwo'` |
| `cadre_uid` | `string` | Yes | Server only | Notification target; ownership begins at acknowledgement |
| `date_key` | `string` | Yes | Server only | `'YYYY-MM-DD'` (`Asia/Jakarta`) |
| `alert_type` | `string` | Yes | Server only | `'missed'` |
| `priority_rank` | `string` | Yes | Server only | `'P1'` (if `lives_alone`) else `'P2'` |
| `status` | `string` | Yes | Server/Callable | `'open' \| 'acknowledged' \| 'resolved_safe' \| 'escalated_to_complaint' \| 'emergency_triggered'` |
| `push_status` | `string` | Yes | Server only | `'pending' \| 'sending' \| 'accepted' \| 'failed' \| 'expired'` |
| `push_attempts` | `int` | Yes | Server only | `0..3` (hard stop at 3; no 4th send) |
| `sending_at` | `timestamp \| null` | No | Server only | Timestamp when current worker claimed lease |
| `claim_expires_at` | `timestamp \| null` | No | Server only | Lease timeout (`sending_at + 120s`) |
| `last_attempt_at` | `timestamp \| null` | No | Server only | Last FCM call timestamp |
| `next_retry_at` | `timestamp \| null` | No | Server only | Backoff + jitter schedule |
| `expires_at` | `timestamp` | Yes | Server only | `EOD_WIB` (`23:59:59 Asia/Jakarta`) |
| `last_push_error` | `string \| null` | No | Server only | Last transient/permanent error code |
| `triggered_at` | `timestamp` | Yes | Server only | Server timestamp when alert created |
| `acknowledged_by_uid` | `string \| null` | No | Cadre TX | Cadre UID who claimed alert |
| `acknowledged_by_name` | `string \| null` | No | Cadre TX | Denormalized Cadre name |
| `acknowledged_at` | `timestamp \| null` | No | Cadre TX | Server timestamp (for SLA metric) |
| `follow_up_method` | `string \| null` | No | Cadre TX | `'phone_call' \| 'home_visit' \| 'neighbor_check'` |
| `follow_up_notes` | `string \| null` | No | Cadre TX | Factual observation of at least 10 trimmed characters before closure |
| `attempts` | `array<map>` | No | Cadre TX | Server appends actor, method, note and time; unreachable stays acknowledged |
| `resolution_outcome` | `string \| null` | No | Cadre TX | `'resolved_safe' \| 'escalated_to_complaint' \| 'emergency_triggered'` |
| `escalated_complaint_id` | `string \| null` | No | Cadre TX | Linked `complaints/{id}` if escalated |
| `emergency_triggered_at` | `timestamp \| null` | No | Cadre TX | Set if escalated to PSC 119 emergency |
| `resolved` | `bool` | Yes | Cadre TX | `false` -> `true` upon terminal state |
| `resolved_at` | `timestamp \| null` | No | Cadre TX | Server timestamp (for SLA metric) |

### 4.6 `complaints/{id}`
| Field | Type | Required | Description |
| :--- | :--- | :---: | :--- |
| `complaint_id` | `string` | Yes | Document ID (e.g., `cmp_108`) |
| `elder_id` | `string` | Yes | Target elder ID |
| `elder_name` | `string` | Yes | Denormalized elder name |
| `posyandu_id` | `string` | Yes | `'posyandu_melati_gedongkiwo'` |
| `reporter_uid` | `string` | Yes | Family, Volunteer, or Cadre (if escalated from Missed-Check) |
| `reporter_name` | `string` | Yes | Display name of reporter |
| `cadre_uid` | `string` | Yes | Assigned Cadre UID |
| `nurse_uid` | `string \| null` | No | Assigned Simulated Nurse UID once referred |
| `source_alert_id` | `string \| null` | No | Populated when auto-created from Missed-Check escalation |
| `category` | `string` | Yes | `'not_eating' \| 'cough_cold' \| 'dizziness' \| 'insomnia' \| 'fever' \| 'other'` |
| `onset_label` | `string` | Yes | e.g., `'Since this morning'` |
| `symptom_summary` | `string` | Yes | Non-diagnostic symptom observation |
| `status` | `string` | Yes | `'submitted' \| 'pending_review' \| 'follow_up' \| 'referred_to_nurse' \| 'puskesmas_reply' \| 'resolved'` |
| `cadre_notes` | `string \| null` | No | Cadre follow-up / home-visit observations |
| `home_visit_logged` | `bool` | Yes | Whether cadre logged an in-person home visit |
| `referral_context` | `map \| null` | No | Reason, factual observations, seven dated entries, relevant card fields including allergies and medications; server-generated |
| `resolution_notes` | `string \| null` | No | Required final outcome recorded by the cadre when closing |
| `nurse_notes` | `string \| null` | No | Simulated coordination only; no diagnosis, prescription or treatment advice |
| `is_simulated_referral` | `bool` | Yes | Always `true` in V1 |
| `timeline` | `array<map>` | Yes | Append-only audit events `[{ status, actor_name, actor_role, note, at }]` |
| `created_at` | `timestamp` | Yes | Server timestamp |
| `updated_at` | `timestamp` | Yes | Server timestamp |

### 4.7 `volunteer_invitations/{id}`
| Field | Type | Required | Description |
| :--- | :--- | :---: | :--- |
| `elder_id` | `string` | Yes | Lone elder ID |
| `elder_name` | `string` | Yes | Minimal display name for invitation review, no card or address |
| `posyandu_id` | `string` | Yes | `'posyandu_melati_gedongkiwo'` |
| `volunteer_uid` | `string` | Yes | Target verified volunteer UID |
| `cadre_uid` | `string` | Yes | Inviting cadre UID |
| `distance_meters` | `int` | Yes | Fixed demo value `120`. The prototype does not track a neighbor's location or use this value to assign anyone. |
| `status` | `string` | Yes | `'pending' \| 'accepted' \| 'declined' \| 'cancelled'` |
| `created_at` | `timestamp` | Yes | Server timestamp |
| `responded_at` | `timestamp \| null` | No | Server timestamp |

### 4.8 `danger_signs_ref/{sign_code}` *(Read-Only Catalog)*
| Field | Type | Required | Description |
| :--- | :--- | :---: | :--- |
| `sign_code` | `string` | Yes | `DS01` .. `DS06` |
| `label_en` | `string` | Yes | Exact Figma English label |
| `label_id` | `string` | Yes | Bahasa Indonesia label |
| `kemenkes_ref` | `string` | Yes | `'Pending Stage 2 Official Kemenkes Source Review'` |
| `requires_immediate_119` | `bool` | Yes | `true` |
| `display_order` | `int` | Yes | `1..6` |

---

## 5. Authorization contract for Firestore and callables

The VPS deployment uses [deny-all client rules](../deploy/firestore.vps.rules).
Every business operation goes through a verified Firebase ID token, the
explicit [route list](../functions/src/vps/routes.ts) and a transactional
profile check. Registration, role provisioning, consent, scope and membership
remain separate. The scoped client rules below describe the emulator path.
The VPS pilot accepts explicitly selected fictional test numbers for login.
Normal Kader registration continues to validate Indonesian mobile numbers.

This is a specification, not a deployed rules file. Default deny. Test both document
reads and collection queries with the Emulator Suite. Every query must be bounded
to the caller's authorized scope. Do not grant a global read based solely on the
Puskesmas claim. Do not expose a full document to a client that needs a subset.

**Shared guard:** verify the token, matching UID, profile and claim, active account,
personal consent and current service area. Re-read links and resource ownership
for every sensitive operation. Before activation permit only the caller's own
minimal profile, activation and help. An unverified neighbor may see their status,
not elder records. Server functions using the Admin SDK must perform these checks
themselves. Never trust client-supplied actor, role, timestamps, area or counters.

| Resource | Authorized reads | Mutation boundary |
| --- | --- | --- |
| `users` | Own profile only. Cadre directory returns a scoped projection without tokens via a callable. | Register, link, activate, verify and update device tokens through dedicated services. |
| `elders` | Active linked family, active linked verified neighbor or same-area cadre. | Cadre edits operational fields only. Link changes and derived last-check fields are server-owned. |
| `emergency_cards/current` | Same link or area gate as the elder, explicitly repeated for this subcollection. | Family only via allowlisted update: conditions, allergies, medications, blood type and optional weight. Server marks provenance, resets verification on edits and maintains contacts and summary. No NIK. |
| `daily_checks` | Same link or area gate as the elder. | `submitDailyCheck` creates once. No edit, delete or synthetic normal check from an alert. |
| `alerts` | Same-area cadres only. Never expose delivery metadata to Caregivers. | Scheduler creates; one owner can record attempts or resolve. Only the server changes push fields. |
| `complaints` | Current linked Caregivers and area cadres. A simulated nurse uses a scoped projection of assigned referrals only. | Callables validate each transition, keep the original reporter and append actor and server time. |
| `volunteer_invitations` | Same-area cadre or addressed, verified neighbor after consent. | Verify before inviting. Only the addressee may accept or decline. Cancellation and unlinking are cadre actions. |
| `sync_hints/{uid}` | Own document only for an active, authorized account. | Server updates a timestamp when a report or assignment changes. The client reloads the scoped session. |
| `danger_signs_ref` | Authorized users; the static guide and direct emergency launcher must not depend on a network read. | Seed only. |

Deny direct client writes to protected records. Queue offline Daily Checks in a
per-user outbox; retry via the same callable on reconnect. Distinguish pending
from synchronized. Revalidate the original WIB date and current assignment.
Reject stale submissions without changing their date. A late same-day check
does not close an existing alert. Emergency access must remain independent of
a pending write, an unavailable cache or a follow-up save error.

**Required negative cases:** unregistered number, claims mismatch, unconsented user,
unverified or unlinked neighbor, cross-area cadre, family attempting to edit a
derived field, neighbor editing a card, and unassigned nurse reading a case.
Test a duplicate check from two users, concurrent alert claims, rollback of failed
escalation and competing invitation acceptances at two of three links.

---

## 6. Composite Indexes (`firestore.indexes.json`)

~~~json
{
  "indexes": [
    {
      "collectionGroup": "alerts",
      "queryScope": "COLLECTION",
      "fields": [
        { "fieldPath": "posyandu_id", "order": "ASCENDING" },
        { "fieldPath": "resolved", "order": "ASCENDING" },
        { "fieldPath": "priority_rank", "order": "ASCENDING" },
        { "fieldPath": "triggered_at", "order": "DESCENDING" }
      ]
    },
    {
      "collectionGroup": "alerts",
      "queryScope": "COLLECTION",
      "fields": [
        { "fieldPath": "push_status", "order": "ASCENDING" },
        { "fieldPath": "next_retry_at", "order": "ASCENDING" }
      ]
    },
    {
      "collectionGroup": "daily_checks",
      "queryScope": "COLLECTION",
      "fields": [
        { "fieldPath": "elder_id", "order": "ASCENDING" },
        { "fieldPath": "date_key", "order": "DESCENDING" }
      ]
    },
    {
      "collectionGroup": "complaints",
      "queryScope": "COLLECTION",
      "fields": [
        { "fieldPath": "posyandu_id", "order": "ASCENDING" },
        { "fieldPath": "status", "order": "ASCENDING" },
        { "fieldPath": "updated_at", "order": "DESCENDING" }
      ]
    },
    {
      "collectionGroup": "complaints",
      "queryScope": "COLLECTION",
      "fields": [
        { "fieldPath": "nurse_uid", "order": "ASCENDING" },
        { "fieldPath": "status", "order": "ASCENDING" },
        { "fieldPath": "updated_at", "order": "DESCENDING" }
      ]
    },
    {
      "collectionGroup": "volunteer_invitations",
      "queryScope": "COLLECTION",
      "fields": [
        { "fieldPath": "volunteer_uid", "order": "ASCENDING" },
        { "fieldPath": "status", "order": "ASCENDING" },
        { "fieldPath": "created_at", "order": "DESCENDING" }
      ]
    }
  ],
  "fieldOverrides": []
}
~~~

---

## 7. Deterministic backend operations

The [VPS clock](../functions/src/vps/clock.ts) implements the WIB schedule
below without deploying Cloud Scheduler. The seven-day summary is committed
inside the Daily Check transaction on the VPS. Firestore triggers and the
two manual demo actions below apply only to the local emulators.

| Function Name | Trigger Type | Core Logic & Concurrency Safety |
| :--- | :--- | :--- |
| `registerCaregiver` / `linkFamily` | Same-area cadre | Guard the phone, subtype and area. Record a pending profile. A family link requires a relationship and must never silently replace another link. |
| `activateMyAccount` | Authenticated profile owner | Verify identity and personal confirmation. Set consent server time once and activate. Do not grant a neighbor link. |
| `verifyVolunteer` / `sendVolunteerInvitation` | Same-area cadre | Verify identity and relationship, then invite a verified neighbor to an active eligible elder. Do not grant access while pending. |
| `unlinkVolunteer` | Same-area cadre | Remove the exact link and release a neighbor slot once in a transaction. Invalidate affected access. |
| `submitDailyCheck` | Linked Caregiver | Verify all three answers, server WIB date and active link. Derive flag and create a unique elder/date document transactionally. On conflict return the existing authorized record. |
| `submitComplaint` / `followUpComplaint` | Linked Caregiver / area cadre | Create `submitted`, then queue as `pending_review`. Cadre records `follow_up`. Deduplicate retries and append events. |
| `referComplaint` / `replyToReferral` / `resolveComplaint` | Area cadre / assigned simulated nurse / area cadre | From `follow_up`, refer with a limited snapshot or resolve directly. For referrals, bind the recipient, record `referred_to_nurse` and `puskesmas_reply`. A reply leaves the report open. Only a cadre records the final outcome and `resolved`. |
| **`morningReminderJob`** | VPS clock `30 8 * * *` (`Asia/Jakarta`) | Queries active elders without today's `daily_checks/{elder_id}_{date_key}`; sends generic FCM reminder to assigned caregiver/volunteer tokens. |
| **`missedCheckSweepJob`** | VPS clock `0 16 * * *` (`Asia/Jakarta`) | Calls pure deterministic `runMissedCheckSweep(db, jakartaDateKey())`. In one transaction recheck active status, missing Daily Check and missing alert before creating `alerts/{elder_id}_{date_key}_missed`. Assigns `P1` if `lives_alone == true`, else `P2`, `expires_at = EOD_WIB`. |
| **`fcmRetrySweepJob`** | VPS clock `*/5 * * * *` (`Asia/Jakarta`) | Marks `'expired'` if `NOW >= expires_at` (retaining Firestore alert). Runs **Firestore Transaction**: if `push_attempts >= 3` -> sets `'failed'` (no 4th send); else claims `'sending'` + lease `120s` + `push_attempts++`. Sends generic FCM push (zero PHI). Sets `'accepted'` on broker success; transient error < 3 schedules bounded exponential backoff + jitter + `Retry-After`. |
| **`onDailyCheckWrite`** | Emulator trigger or VPS Daily Check transaction | Updates `elders/{elder_id}.last_check_date_key` & `last_check_flag`, recomputes last 7 `Asia/Jakarta` days from `daily_checks`, and writes system-derived `seven_day_summary` onto `elders/{elder_id}/emergency_cards/current`. |
| **`acknowledgeMissedAlert`** | Callable (`cadre` role) | **Firestore Transaction:** verifies `alert.status == 'open'` and matching `posyandu_id`. Atomically sets `status: 'acknowledged'`, `acknowledged_by_uid`, `acknowledged_by_name`, `acknowledged_at: SERVER_TIMESTAMP`. |
| **`resolveMissedAlert`** | Callable (`cadre` role) | **Firestore Transaction:** verifies same area, `alert.status == 'acknowledged'` and `acknowledged_by_uid == caller.uid`. Validates `follow_up_method` & `follow_up_notes` (min 10 chars). Requires one explicit outcome: `resolved_safe`, `escalated_to_complaint` (atomic linked complaint creation), or `emergency_triggered`. Set terminal status, owner audit and server timestamps. An unreachable attempt keeps the claim open under the same owner with no terminal outcome. |
| **`respondVolunteerInvitation`** | Callable (`neighbor` role) | **Firestore Transaction:** verify pending invitation, active matching recipient, area, verification and eligible elder. Decline changes invitation only. Accept checks free link and `assigned_elder_count < 3` before atomically incrementing, linking and marking accepted. Reject retries without double counting. |
| **`triggerDemoMissedCheckSweep`** | Callable (`cadre` role, `DEMO_MODE` guard) | Executes the **exact same `runMissedCheckSweep()`** function on demand for live pitching demo at 08:30–12:10 WIB. |
| **`resetDemoSeed`** | Callable (`cadre` role, `DEMO_MODE` guard) | Restores the 18 synthetic Kelurahan Gedongkiwo elders, 7-day check history, 2 active complaints, 1 pending volunteer invitation, and 3 deliberately unchecked elders (2 lone elders + 1 family elder). |

---

## 8. Synthetic Seed Dataset Specification (Kelurahan Gedongkiwo, Yogyakarta)

The 18-senior fixture below is reserved for the local demonstration.
The separate VPS pilot starts with two synthetic seniors and the configured
account slots. The [operator command](../functions/src/vps/provision.ts)
can add slots later without replacing existing user consent or case history.

- **Posyandu Area:** `Posyandu Lansia Melati — Kelurahan Gedongkiwo, Kemantren Mantrijeron, Kota Yogyakarta` (`lat: -7.8172, lng: 110.3568` bounding box).
- **Local workflow fixtures** include 3 family and 2 neighbor Caregivers, 2 cadres and 1 simulated Puskesmas account. Use the [local emulator guide](FIREBASE_LOCAL.md). Each request prints a fresh code in the emulator terminal. The original device demo uses its own account picker.
  1. **Family Caregiver:** Ratna Sari (`+628111000001`) has linked seniors including Siti Aminah (74) and Hendra (79). Both have synthetic family-reported card data.
  2. **Verified neighbor:** Bima Pratama (`+628111000002`) has two assigned seniors. The demo starts with a pending invitation for Lastri.
  3. **Posyandu cadre:** Dewi Kartika (`+628111000003`) and Rina Lestari (`+628111000005`) manage the same area for concurrency checks.
  4. **Puskesmas (simulated):** Budi Santoso (`+628111000004`) sees Hendra's assigned referral and has no access to the senior directory.
- **18 Synthetic Elder Profiles:**
  - **5 Lone Elders (`lives_alone: true`)** — 2 deliberately left unchecked today so `triggerDemoMissedCheckSweep` immediately generates **2 `P1` priority alerts**.
  - **13 Family-Assisted Elders (`lives_alone: false`)** — 12 checked today (with 7-day history), 1 unchecked today (generates **1 `P2` Alert**).
- **Seeded Active Complaints (2):** 1 in `pending_review` (Mrs. Siti Aminah — *Loss of appetite*), 1 in `referred_to_nurse` (Mr. Hendra — *Dizziness & fatigue*).
