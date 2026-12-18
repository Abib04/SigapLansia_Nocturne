# SigapLansia landing page

The separate [admin dashboard](https://sigaplansia.my.id/dashboard)
uses the [owner session](../docs/VPS.md#web-administration) on the same
HTTPS origin. Run `node admin.test.mjs` after building to check the UI
with synthetic users. Run `node admin.test.mjs --public` to check the
login page and anonymous rejection without credentials or real edits.

The Indonesian and English page includes a daily check simulation and a
rotatable phone with family, Posyandu and simulated Puskesmas views.
The [public demo](https://sigaplansia.my.id/#demo) starts at `/#demo`. Sample answers live in memory until
the dialog closes. The page makes no requests to the pilot API or Firebase.

The [live site](https://sigaplansia.my.id/) features a family portrait
with morning, afternoon and night controls. Each example opens a related
feature. The times illustrate a sample day and do not schedule messages.

## Local preview

Use Node 22 and npm in this folder. Fonts come from [the Flutter project](../app/assets/fonts/OFL.txt).

```sh
npm ci
npm run build
npm test
npm run preview
```

Open [the preview](http://127.0.0.1:4181/). The local server binds to
loopback and serves only files in the current build manifest. A normal
build keeps the APK download unavailable. No credentials are needed.

Tests use an isolated headless Chrome. On other platforms set
`CHROME_EXECUTABLE` to the Chrome executable path. Test screenshots under
`build/test/` include eleven viewport widths from 320 to 1920 pixels, reduced
motion and a WebGL-disabled case. The suite covers both Daily Check result
branches, the role buttons, phone drag and rotation, animated WebGL, FAQ, English
copy, mobile navigation and the release download when available.

Run `node test.mjs --public` to exercise the [published site](https://sigaplansia.my.id/)
over HTTPS. This mode requires a working Android APK link. It checks the
downloaded file name and SHA-256 without installing the app and writes
screenshots to `build/test-public/`.
Check that the first line shows `Testing https://sigaplansia.my.id`.
Some PowerShell configurations drop the flag when passing it through npm.
The tests use only sample answers and require no sign-in.

## Release

1. Place the approved development-signed test build at
   `../app/build/cloud_qa/SigapLansia-1.0.0-14-universal.apk`. The APK supports
   ARMv7, ARM64 and x86-64 on Android 7.0 or later. This release uses
   [Traccar Cloud](../docs/VPS.md#traccar-cloud-and-firebase-custom-authentication)
   and the team SIM. Use only synthetic senior data. Preserve the versioned
   URLs for builds 6, 8, 10, 11 and 12. Builds 8 and 10 need the previous SMS provider.
2. Run `npm run release` then `npm test`. The build checks the expected
   APK SHA-256 pinned in [build.mjs](build.mjs) and fails on a mismatch.
   The download test pins the expected SHA-256 independently in [test.mjs](test.mjs).
   Review any new binary, signing certificate, user-facing build details
   and digest together before changing this pin.
3. Copy only the paths listed by `build/manifest.sha256` from `build/site/`
   into a new release directory. Old assets can remain after a local build.
   Keep the manifest outside the web root and check all file digests before
   switching `/var/www/sigaplansia-web/current` to this release.
4. [HTTP](deploy/http.conf) serves the ACME challenge from the separate
   `acme` directory. [HTTPS](deploy/https.conf) serves only static files for
   the apex domain. Keep the API host, TLS certificate and backend separate.
   Check Nginx configuration, HTTPS, the APK digest and existing site health
   after switching. The old family link redirects to the previous pilot path. For backward compatibility, link `SigapLansia-Brand-arm64.apk`, `SigapLansia-Azure-Pilot-arm64.apk` and `SigapLansia-Access-arm64.apk` to the current APK in each release.
   For rollback, restore the previous site configuration and matching
   `current` symlink, validate Nginx and reload it gracefully.

## Assets

The site shares its logo, favicon and touch icon with the app. To regenerate these assets on Windows from the supplied PNGs, run [branding/build.ps1](../branding/build.ps1) before rebuilding the site.

The build inlines [the original SVG illustration](src/keluarga.svg).
[Scene styles](src/garden.css) control the lighting, sun, clouds, stars and moon.
[The social preview](src/assets/sigap-share.png) is a 1200 × 630 render of the new hero.
Three.js renders the butterfly and feature icons in [models.js](src/models.js).
The icons have WebP fallbacks. The phone uses CSS transforms
and HTML controls. Lucide and Three.js license notices ship in `licenses.txt`.
Poppins and Instrument Serif licenses ship in `assets/OFL.txt` and
`assets/instrument-OFL.txt`.

[Aurai](https://motionsites.ai/design/wellness-hero) informed the blue palette.
