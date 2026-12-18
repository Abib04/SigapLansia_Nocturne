# SigapLansia user acceptance test worksheet

**Prepared 15 December 2026 · No participant trials recorded.** Use a new row
per participant attempt. Keep automated results in the
[development log](DEVELOPMENT_LOG.md). The [local walkthrough](FIREBASE_LOCAL.md)
lists the synthetic accounts, ports and reset procedure.

## Build and environment

### Build 12 · Kader device check, 18 December 2026 WIB

The installed Android package on the Xiaomi M2007J20CG (Android 12)
reported version 1.0.0, code 12. Its SHA-256 matched the [released APK](https://sigaplansia.my.id/SigapLansia-1.0.0-12-arm64.apk)
(`a0d485fc48a3a05b9834aa8a803ddd95da1c68f070bd37f7d712702f8ed068bd`).
Codex operated the app over USB with the owner's approval. This was an
engineering check with synthetic records in the team's connected Posyandu.
No participant time was measured.

| Step | Observation |
| --- | --- |
| Reopen the app | The existing Kader session opened without another OTP. Overview showed zero seniors, checks and outstanding checks. |
| Check notifications | Android allowed notifications. The warning was absent on Overview. Device registration on the server and delivery still need independent confirmation. |
| Add two seniors | Each save returned to Senior Records. The list showed Siti Aminah and Budi Santoso once each, both marked **Lives alone** and **Not checked**. The living arrangement makes them eligible for a Neighbor assignment. |
| Check Neighbor access | The directory showed an active Neighbor. Neighbor assignments initially showed **Needs verification** and **0/3**. After the owner's actions, both invitations appeared as pending. |
| Confirm assignment | The owner reported that the Neighbor accepted Siti. After the Kader app resumed, Siti appeared as assigned with an **Unlink** control. Budi's invitation was still pending at this checkpoint. |
| Check Daily Check visibility | Overview changed to **2 Seniors**, **1 Checked**, **1 Not checked**. Senior Records showed Siti as checked and Budi as not checked. This confirms visibility on the Kader phone. The sender's confirmation screen and completion time were not observed. |
| Prepare the third role | The Kader could open **Register Puskesmas**. The team deferred registration and sign-in while the third handset was unavailable. |

Leave Budi unchecked for the
16:00 WIB sweep. Confirm Kader follow-up, a Puskesmas referral and reply,
and the final outcome on the Caregiver phone. Record handset notifications
separately from in-app status updates.

### Build 8 · Kader registration

**17 December 2026 WIB · Passed on the project owner's Android phone.**
The owner confirmed receipt of a real [VerifyNow SMS](VPS.md#message-central-verifynow).
The app displayed **Number verified** and opened the Kader dashboard
with zero seniors and zero active missed-check alerts.

Next, reopen the app to check session persistence. Then sign out and use
the same number to sign in. Confirm the original Posyandu opens without
registering again.

### Build 8 · Managed accounts

**17 December 2026 WIB · Neighbor login confirmed on the server.**
After a Kader registered the neighbor, the original SMS check still rejected
the correct number. The corrected check allowed initial activation. Firebase
then showed a successful sign-in and an active account. This evidence does
not establish access to any senior record. Family and Puskesmas login passed
in the emulator and still need device checks.

### Build 6 · Firebase Phone trial

**Build 6 · Published Android update** — Android arm64, development
signature, SHA-256 `00eaca65066ca6836ca1b4bb30747e726b23184c74c206fa7a3e08b993777406`.
The owner reported reaching the Kader dashboard before this update.
The build 6 phone trial is pending. Use the matching [API and SMS setup](VPS.md#phone-registration-build).
Keep OTPs, phone numbers and personal data out of the results.

- [ ] Update build 5 in place. Check the launcher icon and header, then confirm the Kader still sees the same Posyandu.
- [ ] Open Records and Alerts. Check that returning to Overview keeps the signed-in role. Verify larger text and scrolling on the device.
- [ ] As a Caregiver, change a previous answer, complete all three steps, save once and reopen history. Verify emergency access when offline.
- [ ] Confirm Puskesmas opens assigned referrals. Check Help and Account and verify that the Kader directory stays hidden.
- [ ] Verify receipt on a consenting user's Indonesian phone. Test retry and sign-out.
- [ ] Create an empty Posyandu. Join it from a second Kader phone with an invitation.
- [ ] Register a Caregiver and Puskesmas contact. Check consent and pause/restore for both.
- [ ] Confirm the staff account can only read its own referrals. Check cross-site isolation.

### First team trial after the reset

For the Spark trial use the three new fictional numbers configured in
Firebase. Each tester uses the matching private code on their own phone.
The app's SMS button starts verification without sending a text message.
For build 6, real Firebase SMS requires billing and each phone owner's consent.
Build 8 uses Message Central for SMS delivery.
The sample senior, address, observations and referral must be fictional.

| Tester | Action | Expected result |
| --- | --- | --- |
| Kader | Choose **Register as a Kader** and **New Posyandu**. Enter name, site and locality. Accept verification and enter the matching code. | The new dashboard starts with zero seniors and no previous cases. |
| Kader | **Add senior** → **Save senior**. Choose **Register Caregiver** → **Family**. Link the new senior to the first teammate and set a relationship. | One family account is awaiting activation. No SMS is sent merely by adding a contact. |
| Kader | **Manage accounts** → **Register Puskesmas**. Enter the fictional facility, staff name and second teammate's phone. Choose **Save Puskesmas**. | The clinic contact appears in the same Posyandu. |
| Each teammate | Use the main phone sign-in screen, verify the registered number and confirm the correct profile and consent. | The family account sees the linked senior. The clinic sees an empty referral inbox. |
| All three | The family sends a non-urgent report. The Kader records follow-up and refers it. The clinic replies. The Kader closes the report. | Only the intended contact sees the referral. The family can check the timeline. |

| Build | File | SHA-256 |
| --- | --- | --- |
| T4-D2 | ARM64 debug APK, `lib/main_emulator.dart` | `0A4AD6DCF8F7E627B794187018A2B0A12DE2A85FF1000F0219531AD899114392` |
| T4-R2 | ARM64 release build, development signing | `CB4CA2A8A36006859326862F201E7EB5D1CB61F1DFAC5267283FE5CE031D3149` |
| ID-6 | [Android update with illustrated role dashboards](https://sigaplansia.my.id/SigapLansia-1.0.0-6-arm64.apk), development signing | `00eaca65066ca6836ca1b4bb30747e726b23184c74c206fa7a3e08b993777406` |
| ID-5 | Previous Android update with SigapLansia artwork, development signing. Its public link now serves build 6. | `3b313bb7d2d7aa262458d93b6186da9e09c4d5b21a3926824b55acba258edf16` |
| ID-4 | Previous Android registration APK, development signing. Its public link now serves build 6. | `58d7eb1848a69f1705bfee44878af6d557b236abcddfe1343ae7cae7d4c21d1f` |
| ID-3 | Retired cloud pilot, Android ARM64, 1.0.0 build 3, development signing | `870eb826504f3520c51f47deedad9097270308c81c1ce79dc191012820d1322b` |

Use T4-D2 with the USB emulator setup. T4-R2 verifies release packaging.
Only the debug build includes the local HTTP exception.

Confirm the installed build before recording a trial. Use a new ID and hash
for any rebuild. Record the Git revision separately once published. Keep the
emulator terminal private. Use fictional data, anonymous participant codes
and explicit participant consent. Do not record phone numbers or OTPs.
Stop at the dialer. Do not place a call or send a WhatsApp message.

## Engineering run · 15 December 2026 WIB

T4-D2 replaced the previous demo on a Xiaomi M2007J20CG running Android 12
at 20:24. Both APK signatures and hashes were verified. ADB drove the phone
UI. Separate test clients used the local Functions API on Windows. These
technical checks use synthetic data and do not count as participant trials.

| Scenario | Observed result |
| --- | --- |
| Login | Ratna and Bima opened family and neighbor views. Dewi opened the Kader dashboard. Budi saw the simulation badge and assigned inbox. |
| Interrupted save | Removing the Functions tunnel before saving Siti's check produced **Waiting to sync**. The laptop saw 15/18 and zero checks for Siti today. Restoring the tunnel and retrying produced **Synced**, 16/18 and exactly one record for Siti. |
| Follow-up | The demo sweep created two P1 alerts. A second sweep added zero. Dewi claimed Lastri on the phone and recorded a simulated home visit and outcome. The detail showed the owner, timestamps and action. |
| Referral | Laptop clients referred Siti and replied as the assigned account. The phone timeline updated automatically. The server rejected nurse closure and accepted Kader closure. All six events appeared. Budi also replied to Hendra's case from the phone. The Kader client received it. |
| Offline restart | After stopping the app and disconnecting all three USB tunnels, the phone opened Siti's cached card. It showed last sync, reported facts and seven dates including today's saved check. Phone radio settings stayed unchanged. |
| Handoffs | The dialer displayed 119. Google Maps and WhatsApp opened from the card. No call was placed and no message was sent. |
| Neighbor access | Bima accepted Lastri's invitation and reached 3/3. The Kader client removed the link. The phone hid the open card's details and kept the general dialer shortcut. The server returned to two assignments. |
| Reset | Before the fix, a reset left five demo notifications and a visible reminder. After the fix, the area had zero stale notifications. The phone returned to Dewi's dashboard with 15/18 checked, two reports and no alerts. |

The first two simulated deliveries failed because the assigned second
Kader had no active consent. After both demo Kaders activated their
profiles, a fresh sweep and local dispatch accepted two P1 and one P2.
The run used the demo trigger and a local job invocation. An automatic
16:00 WIB run, real SMS and FCM delivery remain unverified.

## Engineering run · 16 December 2026 WIB

The Android 12 Xiaomi M2007J20CG had the same build 2 as the web download.
The login screen indicated that Phone Auth was disabled. The Android error
instead identified the SMS region policy. The provider was enabled but
the project allowed no regions. Before login, the emergency panel displayed
six signs and the empty cache message. No call was made.

Build ID-3 updated the existing installation via ADB. The installed APK
matched the web release byte for byte. The device used Wi-Fi, with no ADB
reverse rules. The screen listed all four Indonesian demo accounts with
their roles. Selecting Dewi and requesting a code reached the Firebase
verification form. This test used the public cloud project and counts as
an engineering run only. No participant timing was collected.

## Facilitator checklist

| ID | Task given to participant | What to check |
| --- | --- | --- |
| P | Register a family Caregiver and a neighbor. Have each sign in. | No self-registration, pre-consent access or invitation before verification. Check unrelated records stay hidden. |
| A1 | As Ratna, record today's Daily Check for Siti. | Start on tap of Daily Check. Stop at confirmed save. Record pending sync separately. Target under 30 seconds. |
| A2 | As Dewi, find who still needs follow-up. | Run the demo sweep. After A1, Hasan and Lastri should be P1. A fresh reset before A1 also gives Siti at P2. |
| A3 | As two Kaders, try to claim the same alert. Record one unsuccessful contact. | One owner, method, minimum ten-character note and WIB time. Neither a failed contact nor a late check closes the case. |
| A4 | Finish three separate alerts with different outcomes. | Safe closure, one linked report, emergency view. Retry a failed escalation. Check ownership and no duplicate. |
| B1 | Submit a complaint and have the Kader record a follow-up and close it directly. | Verify four timeline states with the reporting Caregiver. |
| B2 | Refer a second report, reply in the assigned simulated inbox and close as Kader. | Seven dates, allergies, medications, simulation labels and six statuses. Check a second unassigned account cannot see the referral. |
| C1 | Open emergency help after a signed-in restart with the device offline. | Start on opening help. Stop at the dialer screen. Target under 60 seconds. Check last sync, seven dates, six signs and missing-cache behavior. |
| C2 | Find the address, review the handover draft and update a family-reported field. | Check Maps fallback, saved family contact only and no automatic sending. Kader and neighbor cannot edit. |
| C3 | Decline an invitation, then accept another and reach three assignments. | Check only seniors living alone can be invited. Verification remains. A fourth link is blocked. Unlink, reconnect, and check access and cached data again. |
| C4 | Disconnect one client, save a check and reconnect. | One check for the original WIB day. Compare the other client, retry and sign in as a different account. |

## Trial records

Use P01, P02 and so on. Record each role separately. Include unsuccessful and
interrupted attempts. Mark unavailable tasks as untested and list the reason.

| Trial / date WIB | Participant / role | Build / device / OS | Task / network | Completed | Seconds | Assistance | Error or observation | Retest ID |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |

## Issues and follow-up

| Issue | Reproduction / impact | Owner | Fix revision / build | Retest trial | Outcome |
| --- | --- | --- | --- | --- | --- |

## Results to calculate after testing

Report completed without help divided by attempted tasks, both overall and
for B1–B2. Target at least 90%. Report raw counts, timed samples for A1 and C1,
failures, assisted trials and missing tests. Keep retests separate. With zero
attempts there is no measured success rate.
