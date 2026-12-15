# SigapLansia Flutter app

For Stages 1–4, open the [local Firebase guide](../docs/FIREBASE_LOCAL.md).
The [emulator entry point](lib/main_emulator.dart) uses real local Auth,
Functions and Firestore emulators. It is separate from the account picker.

## Original Android demo

This is the **local baseline**. From this directory, run `flutter pub get`,
`flutter devices` and `flutter run -d <android-device-id>`. See the
[repository guide](../README.md) for prerequisites and the full walkthrough.

## Original account picker

Select a synthetic account and accept local storage. No OTP is sent.
The account picker is for local development only.

| Product role | Demo accounts | What can be exercised today |
| --- | --- | --- |
| Caregiver · family | Rani, Bima, Dewi | Check a linked elder and open seven-day history. |
| Caregiver · neighbor | Ayu, Danu | Same actions for two assigned elders each. |
| Kader / Posyandu | Bu Ratna, Pak Arif | Read assigned records on the same device. |
| Puskesmas (simulated) | Perawat Nia | Placeholder; no referrals or elder records. |

Use Rani to check Siti Aminah, then switch to Bu Ratna to read the record.
Switch to Bima to check isolation. The local seed contains 20 elders.
The [V1 specification](../docs/prd.md) targets 18 and replaces manual account
selection with registered-number login, personal consent and automatic routing.

## Verification

Run `flutter analyze` and `flutter test` here. For Android packaging use
`flutter build apk --debug`. Record actual outcomes, including device and
restart checks, in the [daily log](../docs/DEVELOPMENT_LOG.md). Widget tests
do not establish a successful APK build or cloud synchronization.

## Implementation map

- [Demo accounts and assignments](lib/src/data/demo_data.dart)
- [WIB rules and domain types](lib/src/domain/care.dart)
- [Local storage and access checks](lib/src/data/care_repository.dart)
- [Repository tests](test/care_repository_test.dart) and [widget tests](test/app_test.dart)
- [Target role routing and screen IDs](../docs/design_system.md)

The four local enum values are implementation details. Family and neighbor
share the Caregiver experience. Kader registration runs in the emulator entry
point. The [daily module](lib/src/daily/) adds a per-account sync queue,
seven-day history, Kader metrics and simulated alerts to that entry point.
The [follow-up screen](lib/src/missed_alerts/follow_up.dart) shows ownership,
attempts, outcomes and the currently loaded seven days of observations.
[Reports](lib/src/complaints/reports.dart) supports drafts, submission, tracking,
Kader follow-up and direct closure. [Assigned referrals](lib/src/complaints/referrals.dart)
support a simulated coordination reply. [Emergency help](lib/src/emergency/)
can open a previously synchronized card for the signed-in user.
[Neighbor assignments](lib/src/volunteers/volunteers.dart) support verification,
invitations and unlinking. See [Stage 4 tests](test/stage4_test.dart).
