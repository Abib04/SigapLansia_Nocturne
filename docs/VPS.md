# SigapLansia on Ubuntu 24.04

## Phone registration build

The website offers [Android build 15](https://sigaplansia.my.id/SigapLansia-1.0.0-15-universal.apk) for the [Traccar team trial](#traccar-cloud-and-firebase-custom-authentication).
The [build 12 APK](https://sigaplansia.my.id/SigapLansia-1.0.0-12-arm64.apk) remains available for ARM64.
The [build 10](https://sigaplansia.my.id/SigapLansia-1.0.0-10-stitch-arm64.apk) and [build 8](https://sigaplansia.my.id/SigapLansia-1.0.0-8-verify-arm64.apk) downloads are archived. Update before requesting a new SMS.
The original [Android build 6](https://sigaplansia.my.id/SigapLansia-1.0.0-6-arm64.apk) remains available. On 16 December the team removed the four
pilot identities, four fictional sign-in entries and all pilot records.
Use a fresh Posyandu. The older test entries no longer work. For Firebase to send SMS directly to a real Indonesian mobile number on build 6, the Firebase project
must have Phone Auth enabled, Indonesia allowed and [Blaze billing](https://firebase.google.com/docs/auth/limits)
active. Sending SMS can incur charges. The Azure API verifies the Firebase
session and manages memberships. Build 6 uses Firebase as its SMS provider.
For the sign-in flow used by builds 8 and 10, see [Message Central VerifyNow](#message-central-verifynow).

### Three-person trial on Spark · 17 December

Three new Indonesian fictional phone entries are configured for the private
trial. They do not create users or assign permissions. Install build 6 over build 5 and use
the existing **Send SMS code** button. For these entries Firebase sends no
message. Use the matching six-digit test code under Firebase Authentication
→ Sign-in method → Phone → Phone numbers for testing. Keep codes private
and rotate them after the trial. Never use personal numbers as test entries.
Follow the [three-person trial](uat_report.md#first-team-trial-after-the-reset).
Real SMS delivery is a separate test.

1. Run the local tests below and build the VPS package with `node deploy/pack.cjs`.
   Keep direct Firestore client access closed with `deploy/firestore.vps.rules`.
2. Before rollout, review the server changes, phone enrolment policy, SMS
   budget and abuse controls. Configure and verify the signing certificate
   fingerprints for the intended Android release. Keep credentials off Git.
3. Deploy the matching API before distributing a client. It must include
   `registerCadre`, `inviteCadre`, `registerClinic` and `setManagedAccess`.
   The former pilot Posyandu cannot claim new phone numbers in this API version.
4. Build the regular Android client from `app/` without `SIGAP_TEST_PHONES`.

```powershell
flutter build apk --release --target-platform android-arm64 -t lib/main_cloud.dart --dart-define=SIGAP_API_ORIGIN=https://api.sigaplansia.my.id --dart-define=SIGAP_ENABLE_FCM=true
```

5. With a consenting user, verify receipt on a real +62 number outside the
   Firebase test list. Enter the code on the device only. Create a fresh
   Posyandu and confirm no existing seniors appear. Use synthetic records
   to check caregiver consent, the Puskesmas referral boundary, an invited
   Kader, sign-out, pause and restore. Check the next API request after a
   pause. Devices offline may retain previously cached emergency information.

The build 6 APK uses a development signing key. Release signing,
real-phone verification, operational approval of new sites and a privacy
review for handling personal data remain separate rollout decisions.

## Traccar Cloud and Firebase custom authentication

Builds 12 through 14 use the [Traccar Cloud API](https://www.traccar.org/http-sms-api/)
to forward the destination and a six-digit OTP to the team phone. The server
requests SIM 1 with the numeric field `"slot": 0` on every send. It never
retries on SIM 2. Carrier charges can apply and recipients can see the SIM number.
Use a trusted phone and consenting testers with fictional senior data. The
phone needs internet, permission to send SMS and a working SIM in slot 1.
Verify the originating number on a receiving phone before relying on this setup.
Keep Local Service off. Do not expose a phone port to the internet.

The [Azure API](../functions/src/vps/sms.ts) checks membership before delivery
and again during verification. Approved Kader numbers can start a site.
Family, neighbor and Puskesmas accounts registered by a participating Kader
can request a code without a new server entry. Paused, unrelated and
SMS-blocked accounts cannot request one. A valid OTP provides phone
authentication. It grants no new access to senior records.

Azure reserves the daily quota before contacting the gateway. The existing
team limit with the API override is ten attempts per WIB day, with five per number and a
60-second resend interval. Timeouts count. Each challenge is bound to the
provider and phone, expires within five minutes and allows five guesses.
Firestore holds a keyed digest of the code. The server consumes the challenge
before issuing a [Firebase custom token](https://firebase.google.com/docs/auth/flutter/custom-auth).
Provider acceptance alone cannot sign a person in or prove delivery to a handset.
No automatic retry or paid fallback runs.

### Build 14 OTP settings

Install [the API override](../deploy/sigaplansia-otp.conf) as
`/etc/systemd/system/sigaplansia.service.d/90-otp.conf` on the Traccar host.
It sets `SIGAP_TRACCAR_DAILY_LIMIT=10` and caps swap for this service at
24 MiB. The stored provider configuration and usage counters stay intact.
Without the override, Traccar takes the team limit from its credential file.
Run `systemctl daemon-reload` and restart only `sigaplansia.service`.
Check the API health, memory pressure and swap after the restart.

Build 14 waits up to 45 seconds for each SMS request and verification.
Insert the two-route OTP location from the [Nginx example](../deploy/nginx.conf.example)
before the general API location on the SigapLansia API host. Test with
`nginx -t` before a graceful reload. Other routes retain the 25-second timeout.
The app distinguishes a one-minute cooldown from daily limits that renew at
midnight WIB. A disconnected request may still count if the reservation committed.

### Switch an existing VerifyNow pilot

1. Build the VPS package and run the unit and isolated emulator tests below.
   Keep the old API and website releases available. Place the two configuration
   scripts from `deploy/` together in a directory writable only by root.
2. From that directory on Azure, run `sudo python3 -I -B configure_traccar.py stage`
   in a private interactive SSH session. Enter the fresh Cloud Service token
   at the hidden prompt, then type `SIMPAN`. Never paste tokens in shell commands,
   screenshots, source files or chat. The root-only `/etc/sigaplansia/traccar.json`
   retains the approved phones, HMAC secret and quota. Staging sends no SMS.
3. Build the development-signed team APK in `app/` with only the Traccar SMS flag.

```powershell
flutter build apk --release --target-platform android-arm,android-arm64,android-x64 --build-number=14 -t lib/main_cloud.dart --dart-define=SIGAP_API_ORIGIN=https://api.sigaplansia.my.id --dart-define=SIGAP_ENABLE_FCM=true --dart-define=SIGAP_TRACCAR_SMS=true
```

4. Confirm the APK signature, run the [website checks](../landing/README.md#release)
   and verify both release manifests. Point the API symlink at the new release
   and run `sudo python3 -I -B configure_traccar.py activate`. The script replaces
   the provider drop-in and restarts the API. On failure it restores the previous
   settings. Check the health endpoint and rejection of empty SMS requests.
5. Publish the matching site and verify the downloaded APK. A signed-in user
   can keep the existing UID. Builds 8 and 10 cannot submit new codes via Traccar
   because their consent screen describes a different provider. For a device test,
   request one code on an approved receiving phone, enter it there and verify
   the correct dashboard. Never record the code. Avoid resending on a timeout.
6. To restore VerifyNow, run `sudo python3 -I -B configure_traccar.py rollback`
   from the same scripts directory and restore the matching website release.
   Keep the original VerifyNow credential private for rollback. The API
   accepts only one enabled provider at startup.

## Message Central VerifyNow

Android builds 8 and 10 use the [VerifyNow API](https://www.messagecentral.com/product/verify-now/api)
and [Firebase custom authentication](https://firebase.google.com/docs/auth/flutter/custom-auth).
The build 6 download and its Firebase Phone sign-in remain compatible.

The phone list approves Kader enrollment. In an approved owner's Posyandu,
an active Kader can register a family Caregiver, neighbor or Puskesmas
contact. These members can request an SMS immediately while awaiting
activation. Their Firebase identity, role, registering Kader and site must
match. A Puskesmas contact must also be assigned to the site. Paused,
blocked and unrelated accounts cannot use this path. The same checks run
again during verification. Neighbor approval and senior assignment remain
separate from SMS authentication.

1. Run `sudo python3 -I /opt/sigaplansia/current/deploy/configure_messagecentral.py`
   in a trusted SSH terminal on Azure. Enter the full Message Central authentication
   token from Developer Guide → API Credentials, followed by one or more consenting
   Indonesian mobile numbers separated by commas. Exclude all Firebase fictional
   phone numbers. Type `AKTIF` to apply. All inputs are hidden.
2. The installer writes a root-only `/etc/sigaplansia/messagecentral.json`
   and a systemd drop-in under `sigaplansia.service.d/messagecentral.conf`.
   It restarts the API, checks health and rejects an empty request without
   submitting an SMS. A failed check restores the previous configuration.
   Rerun it to change the team list or rotate a token. Empty inputs on
   updates keep their previous values. Enable only one SMS provider at a time.
3. Build the ARM64 client from `app/` without test phone defines.

```powershell
flutter build apk --release --target-platform android-arm64 --build-number=8 -t lib/main_cloud.dart --dart-define=SIGAP_API_ORIGIN=https://api.sigaplansia.my.id --dart-define=SIGAP_ENABLE_FCM=true --dart-define=SIGAP_MESSAGECENTRAL_SMS=true
```

4. Sign out of any existing test session. Choose **Register as a Kader** for a
   new Posyandu or sign in with an existing registered number. Request one SMS,
   then enter the latest six digits on the device only. Verify the correct role
   and Posyandu after restarting the app. The dashboard test alone does not
   exercise the Azure or Firebase portion of this flow.

The API reserves at most five sends per WIB day and three per approved number
with a 60-second cooldown. Timeouts also count. Message Central can charge
for sent messages. There is no retry or provider fallback. The backend binds
an opaque challenge to the provider's verification ID, checks the provider
deadline (up to five minutes) and allows five attempts. Only an explicit
completed verification of the same request can produce a Firebase token.
Existing phone UIDs and membership checks still apply. No OTP is stored.

To suspend this provider, remove only the Message Central drop-in from
the service configuration, reload systemd and restart `sigaplansia.service`.
Keep credentials outside releases and version control. Revoke an exposed
token with Message Central. Avoid logging provider request URLs.

## Web administration

The [owner dashboard](https://sigaplansia.my.id/dashboard) has a dedicated
web credential. It adds no app role. Use a trusted SSH session on Azure to
run `sudo python3 -I /opt/sigaplansia/current/deploy/configure_admin.py`
for initial setup or rotation. Enter a unique password privately twice and
confirm with `AKTIF`. The script writes a salt and scrypt digest to a
root-only systemd credential. It restarts the service, verifies login,
reads the account list and logs out. Rotation ends existing admin sessions.
No password, token, phone or OTP belongs in the repository or screenshots.

Deploy the [site configuration](../landing/deploy/https.conf) with the
dashboard bundles. The exact same-origin `/dashboard/api` route forwards
to loopback. Require HTTPS, the matching origin and an admin-only session.
One admin session lasts 30 minutes. Five login attempts per IP and 30
overall are permitted over 15 minutes. The app's OTP budget is independent.

The page lists registered profiles in live Posyandus, four phone suffix
digits, registration times, last Firebase sign-in, consent activation and
SMS eligibility. The counter shows daily request reservations in WIB.
It does not represent remaining credit or delivery receipts. Updates use a
version check and write an audit event in the same transaction. Admins can
rename, pause, restore or block SMS for an account. Pausing the site owner
also suspends managed SMS eligibility at that site. A Kader cannot reverse
an administrator's pause. Restoring an account preserves any pending consent.
Blocking SMS alone leaves existing app sessions active.

## Opt-in Zenziva SMS trial · Android build 7

**Local experiment only.** For judging, keep the standard build 6 flow
with the designated Firebase test numbers from proposal Table 4.1.
Do not enable the optional service during the V1 walkthrough.

The regular Firebase Phone build above remains separate. The team build sends
consented requests to `/v1/requestSms` and `/v1/verifySms` on the existing VPS.
The server uses [Zenziva Console SMS OTP](https://zenziva.id/docs), then
issues a [Firebase custom token](https://firebase.google.com/docs/auth/flutter/custom-auth)
only after a successful check. This path does not invoke Firebase's SMS sender.
Zenziva can charge for SMS. Check sender approval and OTP eligibility with
Zenziva before paying for anything. The trial credit alone does not establish
sender approval. Never use the regular SMS route for a verification code.

1. Deploy the API package with the SMS feature disabled. Confirm the old
   signed-in client works. Use a single server instance and the existing
   Firebase Admin credential. No new role or public Firestore access is needed.
2. In a trusted SSH terminal on the Azure host, run
   `sudo /usr/bin/python3 -I /opt/sigaplansia/current/deploy/configure_sms.py`.
   Type the Zenziva **User Key** and **API Key** only into the hidden prompts.
   Enter consenting Indonesian team numbers separated by commas. Use
   actual SIMs outside the Firebase fictional list. Never enter an OTP,
   phone list or keys in chat, source control, command arguments or build flags.
3. Confirm locally with `AKTIF`. The installer writes a root-only credential
   and a scoped systemd drop-in. It restarts only SigapLansia and checks the
   local health endpoint. This does not place a message with the carrier.
   Check `https://api.sigaplansia.my.id/healthz` and the SMS route using an
   empty JSON data object. Expect 400 when enabled and 404 when disabled.
4. From `app/` build the private client. Keep the regular public APK separate.

```powershell
flutter build apk --release --target-platform android-arm64 --build-number=7 -t lib/main_cloud.dart --dart-define=SIGAP_API_ORIGIN=https://api.sigaplansia.my.id --dart-define=SIGAP_ENABLE_FCM=true --dart-define=SIGAP_ZENZIVA_SMS=true
```

5. Sign out of any fictional account. For a new owner, choose **Register
   as a Kader**. Use an invitation to join an existing Posyandu. For a
   Caregiver or Puskesmas number, first enroll it from the Kader dashboard.
   Send one SMS and enter its six digits on the receiving device. Confirm
   delivery, UID continuity, profile and access before expanding testing.
   A successful provider submission does not prove delivery.

The API sends a URL-encoded form by POST to the Console host's
`/masking/api/sendOTP/` endpoint. The body contains `userkey`, `passkey`,
`to` (local Indonesian format) and `message`, as shown in the
[Zenziva SMS OTP Node.js example](https://zenziva.id/docs). Keys and codes
stay out of the SMS URL. The separate operator check uses GET
`/api/balance/`. Avoid sharing or logging that URL because its query
contains the credentials. A successful balance check establishes account
access only. It does not establish permission to send an OTP.

Treat a submission as accepted only with success status, a message ID
and a matching destination if supplied. Check the provider's transaction
history before retrying any ambiguous submission. The app receives a
generic failure, while the operator's test tool distinguishes explicit key
errors from permission, sender, rate and balance issues without printing
provider data. Firebase receives the verified phone.
Firestore retains one keyed record per approved number and a daily counter
under `sms_gate`. Challenge digests expire after five minutes and are removed
on use or the fifth wrong attempt. Resending replaces the previous challenge.
Allow 60 seconds between attempts. The installer caps requests at three per
number and five total per WIB day. Rejected or ambiguous submissions also
count. No automatic retries or switching to paid Firebase SMS.

To disable this trial, move the `zenziva.conf` drop-in from
`/etc/systemd/system/sigaplansia.service.d/` to a root-only backup outside
that directory, reload systemd and restart only `sigaplansia.service`.
Custom sign-ins then lose API access. Keep the server credential outside
releases and rotate it through Zenziva if exposed. Changing the HMAC
secret invalidates outstanding challenges and existing SMS proofs.

## Architecture and limits

Flutter signs in with Firebase Phone Auth and sends a Firebase ID token to
the VPS over HTTPS. The service verifies the token, revocation state, phone,
role, consent, area and assignment before returning the authorized data.
Firebase Admin is the only database client in this deployment. Keep direct
Firestore client access denied. The source tree's root `firestore.rules` is
for the separate emulator workflow. The VPS policy is in
[firestore.vps.rules](../deploy/firestore.vps.rules).

Run one Node.js process on this 2 vCPU, 1 GB pilot VPS. The same process
owns the 08:30 reminder, 16:00 missed check sweep and five-minute push retry
in WIB. It checks for unfinished same-day jobs after a restart. It skips
stale morning reminders after 16:00. Daily checks and seven-day summaries
commit in one transaction. Existing dashboards refresh on a timer and on
demand. Revision checks avoid reloading the entire history on unchanged
polls. Manual refresh always fetches the full authorized session.

### Android notification banners

Build 13 registers the high-importance `sigaplansia_care` channel at process
startup on Android 8+. The VPS sets FCM delivery priority to high and requests
sound, vibration and a high display priority for Android 7. While the dashboard
is active the app posts a single system notification using local generic text.
In the background Android handles the FCM notification. Tapping it opens the
standard authenticated app. The recipient rules and retry limits are unchanged.

After updating, open the app, allow notifications and check **Daily checks and
follow-ups** (**Cek harian dan tindak lanjut**). Enable pop-up or floating
notifications where the phone offers that option. Silent channels, Do Not
Disturb and device settings can prevent banners. Devices need working Google
Play services for this FCM client. Check foreground and background delivery
separately on an unlocked phone before recording a device result.

### Caregiver notifications

On the VPS, the 08:30 WIB job groups outstanding checks by Caregiver.
One `notifications/reminder_<uid>_<date>` record drives both the in-app
reminder and the independent push status. Old records without a queue marker
are never replayed. The in-app reminder clears when the relevant checks are
complete. Before a retry the worker checks for a Daily Check or missed alert,
and stops reminder delivery at 16:00 WIB.

The Kader's final missed-check action and each report update or closure
create delivery records in the same transaction as the action. An unanswered
contact attempt leaves the alert open. The API starts a delivery attempt
after commit. A replay of the same action creates no additional records.
Results expire after 24 hours. The worker rechecks Posyandu, active status,
consent and current assignment. Neighbors must also be verified. Only
generic text reaches the lock screen. Names, observations and symptoms stay out
of the notification payload.

Build 15 also queues one generic notification for the assigned Kader in the
same Firestore transaction as a newly saved Daily Check. The API dispatches
it after commit, validates the Kader's current assignment and retries through
the notification worker. The Kader's session shows today's server-confirmed
check in **Notifications** after manual or scheduled refresh. The Refresh
button requests a full authorized session. One check per elder per WIB day
prevents duplicate receipt records. These changes do not create a missed-check
alert or close an existing alert. FCM acceptance and actual handset display
are separate; verify both foreground and background behavior on a registered
Android device before reporting delivery.

The five-minute worker reads `queue_area` and claims a two-minute lease per
record. Transient failures use backoff and a maximum of three attempts
including the first. When no valid token remains, device registration can
resume an unexpired delivery via `waiting_uid` without resetting its budget.
Both fields use single-field Firestore indexes. Acceptance means at least one
FCM request succeeded. A crash after FCM acceptance but before saving the
receipt can still lead to a repeat. Stable Android notification tags limit
duplicate tray entries. Build 6 handles foreground events with its existing
generic prompt and dashboard refresh.

Use synthetic senior records. Firebase Spark does not support actual
verification SMS. The API relies on Firebase to verify phone numbers.
No Cloud Functions or Cloud Scheduler
deployment is needed. Firestore still has usage quotas. Real push delivery
needs Firebase Cloud Messaging, a registered Android device and permission.

## Build and verify on the developer machine

Use Node.js 22 and npm. For emulator tests install the Firebase CLI and
JDK 21. Run from the repository root in PowerShell.

```powershell
npm.cmd --prefix functions ci
npm.cmd --prefix functions run build
npm.cmd --prefix functions test
Set-Location deploy
firebase.cmd emulators:exec --config firebase.test.json --project demo-sigaplansia-vps --only 'auth,firestore' 'npm --prefix ../functions run vps-test'
Set-Location ..
npm.cmd --prefix functions run pack:vps
```

The isolated test uses loopback ports 19199 and 18080. It never calls FCM.
The pack command creates `build/vps/sigaplansia-vps.tar.gz` and its SHA-256
checksum. It includes compiled JavaScript, the npm lockfile, service templates
and this runbook. It omits the entire emulator control surface, credentials,
local settings, client builds and dependencies. Transfer only the two release
files to the authorized deployment account.

## Host prerequisites

- Check the existing services, DNS, free memory and free disk before changes.
  Use a dedicated API hostname pointing to the VPS, a valid TLS certificate,
  systemd, Nginx or the existing reverse proxy, and Node.js 22 with npm.
  Both example units assume `/usr/bin/node`. Adjust this path for other installations.
- Create a dedicated Google service account for `sigaplansia-e50f2`. It needs
  Firestore data access, Firebase Auth user and custom claim administration,
  and FCM send permission if enabled. Avoid project owner or editor access.
  See [Firebase IAM](https://firebase.google.com/docs/projects/iam/roles-predefined-product)
  and [Firestore IAM](https://cloud.google.com/firestore/docs/security/iam).
- Keep the service account file on the server in
  `/etc/sigaplansia/firebase-admin.json`, owned by root, mode 0600.
  Use a secure file transfer. Never send a key or test code in chat,
  put it in a Flutter build, or commit it. systemd supplies a per-service
  copy using [LoadCredential](https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html).
- Set up `/etc/sigaplansia/server.env` and `/etc/sigaplansia/pilot.env` from
  the examples, also root-only. Keep emulator variables out of both.
  For Android alone leave `SIGAP_WEB_ORIGINS` blank. For Web, add only exact
  approved HTTPS frontend origins separated by commas and authorize the Web
  domain in Firebase Authentication.

## HTTPS for a dedicated API domain

Confirm the DNS A record points to the intended public address. If an
AAAA record exists, check IPv6 routing and the IPv6 listeners too. Check
who owns ports 80 and 443 and whether the domain already has a certificate.
If the host already has a proxy or certificate manager, integrate with it
and preserve its other sites. Do not start another proxy on the same ports.

For a new Nginx site using Certbot, replace `api.example.org` in the
two templates with the actual API hostname. Install only the
[HTTP challenge site](../deploy/nginx-acme.conf.example) first. Its only
public files are challenges under a dedicated webroot. On port 80 the API
itself should return 404. Keep port 8787 on loopback throughout setup.

Run the following on the host once the challenge site is in place, using
the actual hostname. Check the contact and subscriber agreement with the
operator before requesting a public certificate.

```bash
sudo install -d -m 0755 /var/www/sigaplansia-acme
sudo nginx -t && sudo systemctl reload nginx
read -r -p 'API hostname without https:// ' api
sudo certbot certonly --webroot -w /var/www/sigaplansia-acme -d "$api" --dry-run
# Continue after a successful dry run.
sudo certbot certonly --webroot -w /var/www/sigaplansia-acme -d "$api" \
  --deploy-hook 'nginx -t && systemctl reload nginx'
```

Check the certificate paths reported by Certbot before enabling the
[HTTPS site](../deploy/nginx.conf.example). Verify the Nginx configuration
and reload it. Leave the HTTP challenge site active. Check the automatic
renewal timer or cron job, then run `sudo certbot renew --cert-name "$api" --dry-run`
using the actual certificate name if it differs. See the
[Certbot webroot and renewal guide](https://eff-certbot.readthedocs.io/en/stable/using.html).

## Install a versioned release

Run from the upload directory as an unprivileged deployment user. Keep any
existing release for rollback. Check the checksum against the local digest.

```bash
set -eu
sha256sum -c sigaplansia-vps.tar.gz.sha256
release=$(date -u +%Y%m%dT%H%M%SZ)
mkdir "$release"
tar -xzf sigaplansia-vps.tar.gz -C "$release"
cd "$release"
npm --prefix functions ci --omit=dev --ignore-scripts --no-audit --no-fund --maxsockets=3
sudo install -d -m 0755 /opt/sigaplansia/releases
sudo install -d -m 0700 /etc/sigaplansia
sudo cp -R . "/opt/sigaplansia/releases/$release"
sudo chmod -R a+rX "/opt/sigaplansia/releases/$release"
sudo ln -sfn "/opt/sigaplansia/releases/$release" /opt/sigaplansia/current
sudo install -m 0644 deploy/sigaplansia.service deploy/sigaplansia-pilot.service /etc/systemd/system/
sudo systemctl daemon-reload
```

After placing the protected configuration files above, check both units with
`systemd-analyze verify`. Start the API with an empty database. Ensure that only one instance owns
the scheduled jobs.

### Four-account Android pilot

Retired on 16 December. The separate bootstrap script is historical.
Do not run the pilot service when starting a fresh Posyandu. Do not add
old test numbers back to the project. Only start the main API service.

```bash
sudo systemctl enable sigaplansia.service
sudo systemctl restart sigaplansia.service
curl --fail http://127.0.0.1:8787/healthz
```

Use the [Nginx example](../deploy/nginx.conf.example) with the correct
hostname and certificate paths in a separate virtual host. Preserve other
sites. Validate using `sudo nginx -t` before reloading. Keep TCP 8787 on
loopback. Check that HTTPS GET `/healthz` succeeds and unauthenticated
POST `/v1/getSession` returns HTTP 401. Health confirms process readiness
only. Use the application to test a consented session and role permissions.

## Build the client

Use the local FlutterFire setup in the project README. From `app/`, enter
the bare HTTPS API origin without any path. Omit `SIGAP_TEST_PHONES`.
Never enter an OTP in the terminal.

```powershell
$api = Read-Host 'HTTPS API origin'
if (-not $api.StartsWith('https://')) { throw 'Check API origin' }
flutter build apk --release --target-platform android-arm64 -t lib/main_cloud.dart "--dart-define=SIGAP_API_ORIGIN=$api" --dart-define=SIGAP_ENABLE_FCM=true
flutter build web --release -t lib/main_cloud.dart "--dart-define=SIGAP_API_ORIGIN=$api"
```

The Android cloud target reads the public Android client fields from
`lib/firebase_options.dart` at build time so native messaging can initialize
before Dart starts. Use the FlutterFire generated format in the README.
The other targets omit these native values. The cloud build uses development signing. Archive
the previous demo APK before building. A build with an example hostname is
only a compilation check. Verify a real build on mobile data with USB removed.
Confirm account consent, a daily check, duplicate recovery, the Kader queue
and a referral round trip. Test notification permission denied and allowed.
FCM acceptance alone does not prove display on a device.

### On-device handoff

1. After SMS is active, disconnect USB and use mobile data. Choose
   **Register as a Kader**, then **New Posyandu**. Verify your own
   number. Confirm the new dashboard has no seniors or accounts.
   Add a fictional senior using **Add senior**, then register a family
   member with their permission. Use **Manage accounts** and **Register
   Puskesmas** for a different consenting contact. Each person signs in
   on their own device and confirms their own details. As Kader,
   allow notifications and look for **Device registered for
   notifications**. Denying permission must leave the queue usable.
   Grant permission again in Android settings and reopen the app to
   retry. Only Caregiver and Kader accounts request device registration.
2. Leave the app in the background. With an eligible unchecked senior
   at 16:00 WIB, record whether a generic notification appeared. Compare
   with the in-app alert and the server attempt count. A new Kader device
   can also requeue an open, unexpired alert from today if the responsible
   Kader or device was missing at the sweep. The next five-minute retry
   keeps the original three-attempt limit. Resolved cases stay closed.
3. Sign out before switching accounts. As the family Caregiver, save a
   Daily Check and reopen the app. Confirm the saved entry and seven-day
   history. Report a synthetic concern. As Kader, follow up and refer it.
   The assigned Puskesmas contact replies and the Kader closes the case.
4. For a neighbor trial, verify the neighbor and invite them to a senior
   living alone. Have them accept, then remove the assignment and refresh
   their account. Confirm the card disappears and an offline submission cannot override the revoked link.
   Log results separately from the automated emulator tests.

## Operations

### Memory protection for the small Azure VM

The [dedicated slice](../deploy/sigaplansia.slice) and
[service drop-in](../deploy/sigaplansia-memory.conf) apply a best-effort
80 MiB memory protection to SigapLansia. Both levels use the same budget.
The service keeps its 384 MiB maximum. This setting does not reserve RAM
or guarantee a login deadline. Check the [systemd resource controls](https://www.freedesktop.org/software/systemd/man/latest/systemd.resource-control.html)
for the host's cgroup hierarchy.

On a matching cgroup v2 host, install the slice at
`/etc/systemd/system/sigaplansia.slice` and the drop-in at
`/etc/systemd/system/sigaplansia.service.d/80-memory.conf`. Keep the other
drop-ins intact. Check both units with `systemd-analyze verify`. During a
maintenance window stop only `sigaplansia.service`, reload systemd and
start the service. Check `ControlGroup`, `MemoryLow`, `MemoryMax` and
`MemorySwapCurrent` with `systemctl show sigaplansia.service`. Verify that the
group is `/sigaplansia.slice/sigaplansia.service` and that HTTPS health passes.
For rollback, restore the previous slice and drop-in state, reload systemd and
start the service again. Do not change the global swap settings.

### Health checks

Inspect service status and recent logs using `systemctl status sigaplansia`
and `journalctl -u sigaplansia --since today`. Monitor Firestore usage
and process memory. Leave tokens, personal data and request bodies out of
logs. To roll back, restore the previous `current` symlink and matching
service file, reload systemd, restart the service and recheck health. Do
not run a seed reset or remove Firestore data during rollback.
