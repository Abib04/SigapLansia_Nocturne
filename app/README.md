# SigapLansia Flutter app

## Phone sign-in and Kader registration

Leave `SIGAP_TRACCAR_SMS`, `SIGAP_ZENZIVA_SMS` and `SIGAP_MESSAGECENTRAL_SMS` unset for the V1 proposal flow. Firebase Phone
Authentication supports the team's fictional Indonesian numbers and
preconfigured codes. No SMS is delivered in these tests. The [optional
SMS client](lib/src/access/sms_access.dart) requires separate VPS setup.

For the build 15 team trial, use the [Traccar
instructions](../docs/VPS.md#traccar-cloud-and-firebase-custom-authentication) with
`SIGAP_TRACCAR_SMS=true` as the only SMS flag. The team phone sends
the six digits. Azure verifies them. Flutter exchanges the custom token with
Firebase Auth. Keep provider credentials out of all app builds.

Use [main_cloud.dart](lib/main_cloud.dart) with the [matching VPS API](../docs/VPS.md#phone-registration-build).
Omit `SIGAP_TEST_PHONES` for the regular phone screen. Only Kader can register.
Caregivers and Puskesmas contacts sign in after a Kader adds their number.
[Download build 15](https://sigaplansia.my.id/SigapLansia-1.0.0-15-universal.apk) for the SIM trial. It adds a Kader notification for a saved Daily Check and manual dashboard refresh. Builds 8 and 10 require the previous provider. [Build 6](https://sigaplansia.my.id/SigapLansia-1.0.0-6-arm64.apk) remains available for Firebase Phone testing on the original client. These builds use a development certificate.

To inspect the [Stitch layouts](../docs/design_system.md#7-screen-map-for-the-48-stitch-references), run `flutter test --dart-define=SIGAP_CAPTURE_UI=true test/stitch_ui_test.dart` from `app/`. The test writes nine synthetic 390 × 884 previews to `build/stitch-ui/` and checks signed-in dashboards at 320 logical pixels with text scaled to 130%. Keep captures out of Git.

The two original PNGs live in [branding](../branding/). Run [build.ps1](../branding/build.ps1) on Windows when replacing artwork of the same dimensions and layout. It generates Android launcher, notification and startup resources, shared app logos and web icons. Rebuild the app and the landing page after regenerating the assets.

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
