# SigapLansia user acceptance test worksheet

**Prepared 15 December 2026 · No participant trials recorded.** Use a new row
per attempt on 16–17 December. Keep automated results in the
[development log](DEVELOPMENT_LOG.md). The [local walkthrough](FIREBASE_LOCAL.md)
lists the synthetic accounts, ports and reset procedure.

## Build and environment

| Build | File | SHA-256 |
| --- | --- | --- |
| T4-D2 | ARM64 debug APK, `lib/main_emulator.dart` | `0A4AD6DCF8F7E627B794187018A2B0A12DE2A85FF1000F0219531AD899114392` |
| T4-R2 | ARM64 release build, development signing | `CB4CA2A8A36006859326862F201E7EB5D1CB61F1DFAC5267283FE5CE031D3149` |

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
