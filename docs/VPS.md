# SigapLansia on Ubuntu 24.04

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

The pilot uses synthetic data only. Keep Firebase on Spark and configure
fictional numbers in Firebase Authentication. The VPS does not provide a
real SMS or WhatsApp OTP service. No Cloud Functions or Cloud Scheduler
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
`systemd-analyze verify`. For a new deployment, provision the selected
pilot profiles before starting the API. Ensure that only one instance owns
the scheduled jobs.

### Provision synthetic accounts

Configure one or more distinct fictional phone numbers under Firebase
Authentication first. Supply only these numbers in E.164 format in
`pilot.env`. The allowed range is `+1 650 555 0100` through `+1 650 555 0199`.
Keep the six-digit codes in Firebase and with the tester. Each slot needs
its own identity. A single family number is enough to test a Daily Check.

| Variable | Synthetic account | Access after profile confirmation |
| --- | --- | --- |
| `SIGAP_FAMILY_PHONE` | Ratna | One family assignment |
| `SIGAP_KADER_PHONE` | Dewi | Kader dashboard and follow-up |
| `SIGAP_NEIGHBOR_PHONE` | Bima | Wait for verification, invitation and acceptance |
| `SIGAP_PUSKESMAS_PHONE` | Budi | Simulated referral inbox |

The oneshot service creates pending profiles and two synthetic seniors.
Additional slots can be added later. Conflicting identities are rejected.
Reruns do not reset consent, daily checks or complaints. The VPS has no
reset, manual sweep or role assignment endpoints. Reopen the session after
provisioning so the client refreshes its claims.

### Four-account Android pilot

The team's private test APK uses these four reserved numbers. The public
family APK has its original one-number allowlist. The operator manages
the codes under Firebase Authentication → Sign-in method → Phone →
Phone numbers for testing. Never add the codes to the app, repo or logs.
Expanding **Demo phone numbers** fills one number. Firebase still verifies
its code. The server checks the role, area, consent and links on each request.

| Fictional phone | Profile | First use |
| --- | --- | --- |
| +16505550101 | Ratna, family | Confirm the profile and consent. Siti is linked. |
| +16505550102 | Bima, neighbor | Confirm and wait for verification. Accept Lastri's invitation before checking in. |
| +16505550103 | Dewi, Kader | Confirm and allow notifications. Review the two seniors and verify and invite Bima. |
| +16505550104 | Budi, Puskesmas simulation | Confirm and open a referral sent by the Kader. The inbox starts empty. |

Additional +62 records in the Kader form are outside this APK's sign-in
allowlist. Use the isolated emulator for extended registration scenarios.
Use fictional data throughout. Never call or message test contacts.

```bash
sudo systemctl start sigaplansia-pilot.service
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
the bare HTTPS API origin without any path, plus the same configured
test number or comma-separated list. Enter no OTP in the terminal.

```powershell
$api = Read-Host 'HTTPS API origin'
$phones = Read-Host 'Fictional E.164 numbers separated by commas'
if (-not $api.StartsWith('https://') -or -not $phones.Trim()) { throw 'Check API origin and test numbers' }
flutter build apk --release --target-platform android-arm64 -t lib/main_cloud.dart "--dart-define=SIGAP_API_ORIGIN=$api" "--dart-define=SIGAP_TEST_PHONES=$phones" --dart-define=SIGAP_ENABLE_FCM=true
flutter build web --release -t lib/main_cloud.dart "--dart-define=SIGAP_API_ORIGIN=$api" "--dart-define=SIGAP_TEST_PHONES=$phones"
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

1. Disconnect USB, enable mobile data and sign in as Dewi. Confirm the
   profile, allow notifications and look for **Device registered for
   notifications**. Denying permission must leave the queue usable.
   Grant permission again in Android settings and reopen the app to
   retry. Only Caregiver and Kader accounts request device registration.
2. Leave the app in the background. With an eligible unchecked senior
   at 16:00 WIB, record whether a generic notification appeared. Compare
   with the in-app alert and the server attempt count. A new Kader device
   can also requeue an open, unexpired alert from today if the responsible
   Kader or device was missing at the sweep. The next five-minute retry
   keeps the original three-attempt limit. Resolved cases stay closed.
3. Sign out before switching accounts. As Ratna, save a Daily Check and
   reopen the app. Confirm the saved entry and seven-day history. Report
   a synthetic concern. As Dewi, follow up and refer it. Reply as Budi.
   Check the timeline as Ratna and close it as Dewi.
4. Verify Bima as Dewi, invite him to Lastri, then accept as Bima.
   Remove the assignment as Dewi and refresh as Bima. Confirm the card
   disappears and an offline submission cannot override the revoked link.
   Log results separately from the automated emulator tests.

## Operations

Inspect service status and recent logs using `systemctl status sigaplansia`
and `journalctl -u sigaplansia --since today`. Monitor Firestore usage
and process memory. Leave tokens, personal data and request bodies out of
logs. To roll back, restore the previous `current` symlink and matching
service file, reload systemd, restart the service and recheck health. Do
not run a seed reset or remove Firestore data during rollback.
