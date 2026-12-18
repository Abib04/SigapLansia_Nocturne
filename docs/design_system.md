# Design System & UI Accessibility Contract — SigapLansia (Final V1)

- **Revision:** 17 December 2026. Target UI for [F1–F8](prd.md). The 48 Stitch screens provide layout references. Use the navigation and permission corrections below. Retain the approved project tokens where the export differs.
- **Primary Mode:** **Light Mode High-Contrast (WCAG AA/AAA)** — mandatory for outdoor Posyandu field use & older caregivers on mid-range Android displays
- **Strictly Prohibited:** Dark glassmorphism, low-contrast neon/bright yellow UI elements, decorative animations that delay emergency actions
- **Synchronized With:** `docs/prd.md`, `docs/architecture.md`, `docs/judging_checklist.md`, and `docs/agents.md`

---

## 1. Exact Color Tokens (Verified from `SigapLansia.fig`)

### 1.1 Brand & Material 3 Light ColorScheme (Primary Production Theme)

| Token Name | Hex | Flutter Constant | Usage |
| :--- | :--- | :--- | :--- |
| `light-primary` / `brand-blue` | `#1D6FD0` | `AppColors.primary` | Primary CTAs, active nav icon, selected chips |
| `light-on-primary` | `#FFFFFF` | `AppColors.onPrimary` | Text/icons on primary buttons |
| `light-primary-container` | `#D6E3FF` | `AppColors.primaryContainer` | Active card highlights, icon badges |
| `light-on-primary-container` | `#003063` | `AppColors.onPrimaryContainer` | Text inside primary container |
| `light-secondary` / `navy` | `#1E3761` | `AppColors.secondary` | Secondary headers, Emergency Medical Summary app bar, Nurse portal header |
| `light-on-secondary` | `#FFFFFF` | `AppColors.onSecondary` | Text on Navy surfaces |
| `light-secondary-container` | `#E8F0FE` | `AppColors.secondaryContainer` | Secondary pills & info banners |
| `light-tertiary` | `#006492` | `AppColors.tertiary` | Neighbor and simulated Puskesmas accents |
| `light-tertiary-container` | `#E6F2FF` | `AppColors.tertiaryContainer` | Info/simulation callout background |
| `light-on-tertiary-container` | `#00344E` | `AppColors.onTertiaryContainer` | Text inside simulation/info callout |
| `light-background` / `surface` | `#F5F8FC` | `AppColors.background` | Default scaffold background |
| `light-surface-bright` / `lowest` | `#FFFFFF` | `AppColors.surfaceCard` | Primary elevated cards & input fields |
| `light-surface-container-low` | `#F1F5FA` | `AppColors.surfaceLow` | Subtle nested containers |
| `light-surface-container` | `#E9EEF3` | `AppColors.surfaceContainer` | Unselected toggle buttons, dividers |
| `light-surface-container-high` | `#DEE5EE` | `AppColors.surfaceHigh` | Disabled fields, inactive progress track |
| `light-on-surface` | `#13233F` | `AppColors.textPrimary` | Primary headings & body text (Contrast > 13:1 on `#FFFFFF`) |
| `light-on-surface-variant` | `#4B5A70` | `AppColors.textSecondary` | Subtitles, metadata, timestamps (Contrast > 6.5:1 on `#FFFFFF`) |
| `light-outline` | `#6B7A90` | `AppColors.outline` | Input borders, inactive icons |

### 1.2 Semantic Status Tokens (Strictly High-Contrast — No Glaring Yellow)

| Semantic State | Main Hex | Container Hex | On-Container Hex | Usage |
| :--- | :--- | :--- | :--- | :--- |
| **Safe / Checked / Resolved** | `#15803D` | `#DCFCE7` | `#14532D` | Daily Check complete, `resolved_safe`, verified volunteer |
| **Attention / P2 / Pending** | `#B45309` | `#FEF3C7` | `#78350F` | `Pending Review`, `P2` alert, `attention` check flag, Offline cache notice |
| **Emergency / P1 / Allergy** | `#BA1A1A` | `#FFDAD6` | `#93000A` | **P1 Lone Elder Missed Alert**, Danger Signs, PSC 119 CTA, Allergy banner |
| **Blue Tint Info** | `#3AA8E8` | `#E8F4FD` | `#003063` | Daily Check question illustrations & guidance cards |

---

## 2. Typography Scale (Font Family: `Poppins` — Bundled Offline)

> **Offline Asset Rule:** Bundle `Poppins-Regular.ttf`, `Poppins-Medium.ttf`, `Poppins-SemiBold.ttf`, and `Poppins-Bold.ttf` in `assets/fonts/` and register in `pubspec.yaml`. Never rely solely on network font loading.

| Token | Size | Line Height | Weight | Letter Spacing | Flutter `TextTheme` |
| :--- | :---: | :---: | :---: | :---: | :--- |
| `display-lg-mobile` | `28sp` | `34sp` | `700 (Bold)` | `-0.25` | `displaySmall` |
| `headline-lg` | `24sp` | `32sp` | `700 (Bold)` | `-0.25` | `headlineMedium` |
| `headline-md` | `20sp` | `28sp` | `600 (SemiBold)` | `-0.10` | `headlineSmall` |
| `title-lg` | `18sp` | `26sp` | `600 (SemiBold)` | `0` | `titleLarge` |
| `title-md` | `16sp` | `24sp` | `600 (SemiBold)` | `0` | `titleMedium` |
| `body-lg` | `15sp` | `23sp` | `400 (Regular)` | `0` | `bodyLarge` |
| `body-md` | `14sp` | `21sp` | `400 (Regular)` | `0` | `bodyMedium` |
| `label-lg` | `14sp` | `20sp` | `500 (Medium)` | `0` | `labelLarge` |
| `label-md` | `12sp` | `16sp` | `500 (Medium)` | `0.10` | `labelMedium` |
| `label-sm` | `12sp` | `16sp` | `600 (SemiBold)` | `0.25` | `labelSmall` |

---

## 3. Spacing, Border Radius & Motion Tokens (From `SigapLansia.fig`)

- **Spacing Scale:** `xs: 4`, `sm: 8`, `md: 12`, `lg: 16`, `xl: 20`, `2xl: 24`, `section: 32`.
- **Page Horizontal Padding:** `20.0dp` (`page-margin`).
- **Border Radius:** `sm: 6`, `md: 12`, `lg: 16`, `xl: 20`, `2xl: 24`, `full: 9999`.
- **Motion:** State change `120ms` (`Curves.easeOut`), Surface enter `240ms` (`Cubic(0.2, 0, 0, 1)`), Surface exit `160ms` (`Cubic(0.3, 0, 1, 1)`).

---

## 4. Accessibility & Field-Usability Contract (10% Rubric Weight)

1. **Touch Targets:** Minimum **`48 x 48 dp`** for all interactive controls (at least `52dp` height for primary CTAs).
2. **Text Scaling Resilience:** Zero `RenderFlex overflow` up to `1.3x` system font scale (`MediaQuery.textScalerOf(context)`).
3. **Explicit UI Feedback States:** Every async screen/action must handle `Loading`, `Empty`, `Error` (with Retry), and `Success`.
4. **Language Consistency:** Clear, concise **English UI** for Final Day pitching clarity, keeping Indonesian proper nouns (`Posyandu Lansia`, `Kelurahan Gedongkiwo`, `PSC 119 YES`).

---

## 5. Copy and state rules for the final app

| Reference text or missing state | Mandatory Replacement Text in Final App | Reason |
| :--- | :--- | :--- |
| *"Volunteer"* as manager | **Posyandu Cadre** (Kader / Posyandu) | Do not confuse the cadre with a Neighbor Caregiver. |
| *"Family / Neighbor"* | **Family Caregiver** / **Neighbor Caregiver** | Two types under Caregiver; no separate public role selection. |
| Mixed referral destinations | **Puskesmas Mantrijeron · Simulation** | One simulated recipient for the V1 pilot. |
| *"Posyandu RW 09 / 42 elderly"* | *"Posyandu Melati — Kelurahan Gedongkiwo, Yogyakarta (18 elders)"* | Sync with Proposal pilot area |
| *"check due by 10:00 WIB"* | *"Daily check cutoff: 16:00 WIB"* | Sync with Proposal Job 2 cutoff |
| *"Medical Advice from Nurse Budi"* | *"Simulated Nurse Triage & Coordination Note (Ns. Budi)"* | Non-diagnostic + V1 simulation honesty |
| *"Provide Medical Follow-Up"* | *"Log Simulated Triage Note"* | Prevents clinical diagnosis claim |
| *(Missing on Nurse screens)* | Persistent top chip: **`SIMULATED V1 WORKFLOW`** | Honest limitations rubric compliance |
| *(Missing on Emergency Card)* | Separate blood type source (**Caregiver-Reported** or **Unknown**) from last sync time and offline status | Data provenance & offline clarity |

---

## 6. Cadre alert screens (F3, judge feedback)

### Screen A: `MissedCheckQueueScreen`
- **Header:** Title *"Missed-Check Alerts"*, subtitle *"16:00 WIB Cutoff • Posyandu Melati Gedongkiwo"*, plus discrete **"Run Demo Sweep"** button (authorized cadre and `DEMO_MODE == true`).
- **Filter Chips:** `Open (N)` | `In Follow-Up (N)` | `Resolved (N)`
- **Alert Card Anatomy (Sorted: `P1` Lone Elders strictly first, then `P2`):**
  - Priority Pill: **`P1 • LONE ELDER`** (`#FFDAD6` fill, `#93000A` bold text, left `4dp` `#BA1A1A` border) OR **`P2 • FAMILY CARE`** (`#FEF3C7` fill, `#78350F` text).
  - Status Pill: `OPEN` | `ACKNOWLEDGED` | `RESOLVED` | `ESCALATED` | `EMERGENCY`.
  - Quick Actions (`>= 48dp`): **Maps**, **Call**, and Primary CTA (**`Acknowledge & Follow Up`** or **`Complete Follow-Up`**).

### Screen B: `MissedCheckFollowUpSheet`
- **Top Context Card:** Elder Name, **`P1 • LONE ELDER`** badge, Last Known Daily Check summary, and **"Acknowledged by Cadre Dewi at HH:MM WIB"** green stamp.
- **Step 1 — Method (`>= 52dp`):** `Phone Call` | `Home Visit` | `Volunteer Neighbor Check`.
- **Step 2 — Factual Observation Notes:** Multi-line input (min 10 chars) with non-diagnostic helper text.
- **Step 3 — Resolution Outcome (3 Distinct Action Cards):** Do not preselect a result. Require the current owner, method and at least 10 trimmed characters before saving.
  1. **`Condition Safe — Mark Resolved`** (`#15803D`) closes the alert only. A Daily Check must come from a linked Caregiver.
  2. **`Elder Unwell — Escalate to Complaint Queue`** (`#B45309`) + inline Complaint Category selector -> atomic Complaint creation.
  3. **`Emergency Help`** (`#BA1A1A`) -> immediately opens **7-Day Emergency Card + PSC 119**. Keep help accessible even if logging fails.

**Alternate paths:** “Unable to reach” records an attempt and keeps the current
owner and `acknowledged` status. If another cadre already claimed it, show their
name and time instead of an active claim button. Display trigger, claim and
resolution times in WIB. A late check updates history but leaves follow-up open.

## 7. Screen map for the 48 Stitch references

Numbers identify exported designs, not executable file paths. Build guarded
routes using [the identity contract](architecture.md). Keep elder, report,
alert and invitation IDs in context. Back returns to the originating role's
screen. Direct URLs and notifications must pass the same guards.

| Screens | Target journey | Review criteria |
| --- | --- | --- |
| 01–06 · Access | Session → registered number → SMS consent → OTP → confirm profile → personal consent → role home | Offer Register as a Kader on the phone screen. A Kader provides a name and either a new Posyandu with its locality or a private invitation. Reuse valid sessions. Offer retry, change number and account help. Hide pilot shortcuts and labels in the regular cloud build. |
| 07–08 · Family | Home → linked elder → check, history, report or card | Select the elder before a shortcut when more than one is linked. Home, Reports (16), Account (43). |
| 09–13 · Daily Check | Three answers → save (11) → result (12) → home or seven-day history (13) | Use F2 wording. No default answers. Show saved, attention or waiting to sync based on data, not manual tabs. Offer 14 for a complaint. Show existing record on duplicate. |
| 14–18 · Reports | Category and onset → sent → list → detail → update | Notes optional. Display six distinct F4 statuses. Keep a failed draft. Label simulated replies, remove treatment instructions and let the cadre close the case. |
| 19–21 · Emergency | Help ↔ six warning signs ↔ card, with direct dialer access | Call 119, saved contacts, WhatsApp and Maps with fallback. No unverified ambulance listing. Display allergy, medication, blood type source, last update and all seven dates. Family edit only. |
| 22–24 · Neighbor | Pending verification → review invitation → accept or decline → Caregiver home | Show current load and 3/3 limit. Decline returns to existing assignments or empty state, never resets verification. Hide Edit Info on 21. |
| 25–27 · Cadre | Overview → records → add or edit elder | Show checked, missing, alerts and complaints separately. Include address, location, lives-alone flag and Maps. Never edit family-reported information. |
| 28–30 · Cadre | Caregiver directory → register family or neighbor → verify and invite neighbor | Duplicate number review, pending activation, family relationship, link removal confirmation. Disable Send Invitation until verified. No family route to neighbor verification. |
| 25 · Manage accounts | Register Puskesmas → first sign-in and consent → assigned referrals | List staff and Caregivers in the current Posyandu only. Confirm pause and restore actions. Only the owner can generate a 24-hour invitation for another Kader. |
| 31–34 · Cadre | Alerts → detail → claim → method and observation → outcome | Apply section 6. Failed escalation keeps the alert open for its owner. Success opens the linked complaint or direct emergency help. |
| 35–38 · Cadre | Inbox → complaint detail → optional referral → referral status | Record follow-up on the same complaint, not a new missed alert. Refer via 37. Include reason, history and relevant card snapshot. Direct resolution can skip 37–38. |
| 39–41 · Puskesmas | Assigned referrals → detail → coordination reply | Referrals, Account, Help. Show seven dated entries, allergies and medication. Sending returns to the assigned queue and updates 17–18 and 38. It does not resolve the report. |
| 42 · Cadre | Record final result → confirm closure → report history | Only the cadre closes. Display outcome, actor and time to the linked Caregiver. |
| 43–45 · Shared | Account, notifications, help and logout | Account correction via cadre. Return to the right home. Use generic lock-screen notifications. Gate every deep link. |
| 46–47 · Recovery | No assignments → contact cadre; error → retry | Preserve input, distinguish empty vs denied vs offline. For a cached card, show timestamp and stale-data notice. If missing, retain dialer access. |
| 48 · Demo | Cadre demo controls → confirm sweep or reset → result | Isolated synthetic data only. Hidden and server-denied outside authorized demo mode. |

### Build 6 implementation

The cloud app groups related references into tabs, forms and detail panels. Caregivers have Home, Reports and Account. Kader have Overview, Records and Alerts. Puskesmas staff have Referrals, Account and Help. The bell shows activity available to the signed-in user. Screen 48 stays out of the cloud app.

Use [shared widgets](../app/lib/src/theme/care_widgets.dart) and [local illustrations](../app/assets/care/) for actions and states. Use initials for personal records. Keep the supplied SigapLansia logo, Indonesian phone prefix and Kader registration flow.

### Build 9 visual review

The [visual tests](../app/test/stitch_ui_test.dart) use synthetic sessions to capture a corresponding state for each of the 48 [Stitch references](https://stitch.google.com/projects/16315462864363190306). From `app/`, run `flutter test --no-pub --dart-define=SIGAP_CAPTURE_UI=true --dart-define=SIGAP_MESSAGECENTRAL_SMS=true test/stitch_ui_test.dart` to write screenshots to `build/stitch-ui/`. The reference viewport is 390 × 884. The suite also exercises compact layouts at 320 × 640 with 130% text scaling. These are navigation and rendering checks. They do not assert pixel equality.

The first phone action validates the number and opens the SMS consent step. Only the confirmed action requests a code. For Kader, **Records** opens senior registration and **Caregivers** opens account management, including the Puskesmas contact, Kader invitations and neighbor verification. Real identities use initials, records use server fields, and only confirmed timeline events appear. The response screen uses permitted coordination notes. Simulation controls require an authorized test session and stay hidden in public login mode.

### Build 10 · Reference export and visual checks

Use the existing [SigapLansia Elder Care App](https://stitch.google.com/projects/16315462864363190306) project. The newer export provides 48 HTML layouts with embedded illustrations. The offline review renders those layouts at a width of 390 pixels. Long reference pages can scroll past the 884-pixel test viewport. All 45 illustration and branding assets used by the app are bundled locally. Never substitute a sample portrait or a sample phone number for an actual contact.

- At 390 × 884 the UI capture test checks that **Send Code** and **Verify** measure 342 × 56. The expected top positions are 616 and 562 with a tolerance of one logical pixel.
- From **Welcome back**, use **Need an account? Contact your volunteer** to find **Register as a Kader** and emergency help. The offline screen keeps a direct emergency shortcut. Consent remains mandatory before sending an SMS.
- On the neighbor home screen, open **Caregiving Invitation** to review the assignment. Accept and decline both require confirmation.
- On **Alerts**, **Start Follow-up** opens the current alert for review. After the Kader claims it, the choice of method and the observation field lead to **Select Outcome**. Choose a result and tap **Save Outcome**. Emergency help opens the dialer options without recording a clinical outcome. Escalation requires completing the linked report.

Keep the masked number, actual resend interval, account initials, permission-dependent controls, and server-backed outcomes. These can differ from the examples in Stitch. The public app must not show simulated accounts, events or contact details to match a screenshot.

### Routing checks before a demo

- 05 **Agree & Continue** → 07 (family), 22/23/24 (neighbor as eligible), 25 (cadre) or 39 (Puskesmas). No links → 46 when appropriate.
- 25/26 **Alerts** → 31; 25 **Start Follow-up** → 32, not Caregiver report 17. Cadre **Reports** → 35, not 16.
- 36 **Refer to Health Center** → 37, not 18. **Resolve Report** → 42 with final notes, not a success toast. Keep complaint follow-up distinct from alert resolution.
- Report timeline: **Submitted → Pending review → Follow-up → Referred to nurse → Puskesmas reply → Resolved**. Show referral stages only when taken; never present skipped steps as completed.
- Show **SIMULATED V1 WORKFLOW** on Puskesmas screens, referrals and every simulated reply, including 17–18, 38 and 42. Sample note: “The cadre will contact the family to coordinate a visit.”
- Exercise all three homes, their back paths, the neighbor cap, the two-cadre conflict and the previously cached card on a narrow device. Test 1.3x text, tap targets and visible retry actions.
