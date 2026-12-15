# SigapLansia rehearsal notes · Team Nocturne

English speaking draft for the existing STACK deck. Use synthetic data
throughout the demonstration. Keep the emulator console and login codes off
the shared screen. Review the [deck checklist](judging_checklist.md) before
export. These are speaker notes for a ten-minute rehearsal.

## 0:00–1:30 · Team, case and problem

“We are Team Nocturne. We chose Case 2, Stronger Communities and Everyday
Services. Imagine a Posyandu Kader coordinating eighteen older residents.
At four in the afternoon, two residents who live alone still have no check
recorded. Who will follow up, and how will the family know what happened?”

Introduce one finding from the team's original research with its source
on screen. Keep the eighteen-person scenario labeled as synthetic.

## 1:30–2:30 · Roles and access

“The Kader registers a Caregiver. Family members and verified neighbors use
the same Caregiver experience. Each person confirms their own profile and
consent. A verified neighbor can accept up to three assignments. The third
role is a simulated Puskesmas worker who sees assigned referrals.”

Show the registration entry, then switch to Ratna. Complete consent before
the timed run. Use the [workflow fixtures](FIREBASE_LOCAL.md).

## 2:30–6:30 · Show one case through to closure

| Time | Presenter action | What the audience should see |
| --- | --- | --- |
| 2:30 | As Ratna, check Siti and save. | One check for the WIB date. The count rises from 15 to 16. |
| 3:00 | As Dewi, run the demo sweep twice. | Two P1 alerts for residents living alone. The second run creates zero new alerts. |
| 3:30 | Claim Hasan's alert and log an unsuccessful contact attempt. | The owner and time remain visible. The case stays open. |
| 4:00 | Log another observation and escalate. Save a follow-up on the linked report. | One linked complaint with a history. Point out the direct resolution option. |
| 4:45 | Refer Hasan with a short factual reason. | The server captures the seven dates and available family-reported fields. Missing entries stay visible. |
| 5:15 | As Budi, select Hasan, review the snapshot and send a coordination note. | The simulation badge is visible. The note leaves the case open. |
| 5:50 | Return as Dewi, show the reply and record the final outcome. | A six-state timeline ends with the Kader's outcome. The closed referral leaves Budi's inbox. |

Use a separate rehearsal for Siti's seeded report with Ratna and Budi if
the audience asks to see family visibility or populated allergy fields.

## 6:30–7:30 · Offline support and limits

“Here is Siti's last synchronized card. The time tells the Caregiver how
old it is. A missing card still leaves direct help available.”

Use a signed-in, previously synchronized device. Show only the dialer
handoff. Do not call or send messages. If the phone has not passed the
device check, describe the tested widget behavior and label the phone
demonstration as pending.

## 7:30–8:30 · Technical approach

- Flutter and Dart use Material 3, Riverpod and GoRouter. The local snapshot
  stores authorized emergency cards for the signed-in account.
- Local Firebase Auth uses test codes. Cloud Functions enforce access and
  transactional updates. Firestore stores the records and refresh signals.
- The local clock and the manual demonstration use the same missed-check
  engine. Cloud scheduling and FCM delivery still need deployment.
- Flutter opens the device dialer, a reviewable WhatsApp draft or Maps.
  Decisions use deterministic rules. There is no in-product AI.

## 8:30–10:00 · Validation, progress and next steps

Show one conflict test and one offline test from the [development log](DEVELOPMENT_LOG.md).
Use actual participant counts and elapsed times from the [UAT worksheet](uat_report.md)
only after testing. Explain which checks remain open. Close with the change
since the semifinal design. The team can now demonstrate who took a missed
check, what they tried and who recorded the outcome.
