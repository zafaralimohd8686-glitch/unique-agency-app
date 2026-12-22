# Coordinated candidate verification — 20 December 2026

## Preservation
Both `backup/pre-integrated-release-2026-12-20` (original main) and `backup/pre-audit-candidate-2026-12-20` (original candidate) were created successfully in all five repositories. No main branch, database document, production rule, credential, or Cloudflare setting was modified.

## Verification
- Admin candidate build: run 50532212578, artifact 17327886003, app-release.apk, ZIP SHA-256 ad76cab3ddf75398d8ba8efb7435b6235791f23ac402b634371f4f3b653120b2.
- Staff candidate build: run 50532215612, artifact 17327836660, app-release.apk, ZIP SHA-256 f2f5361905eb1b14094eaff47a667e3118f885fa2ccd33954a7f74027eb77290.
- Retailer candidate build: run 50532208248, artifact 17327457746, app-debug.apk (NOT permanent release signing), ZIP SHA-256 a8bc86fa971c86a5163ff85b1ccb96f5b811ef026e77af44e1665804fcc760ad.
- Windows web launcher: run 50532564180, artifact 17328030238, UniqueAgencyDesktop.exe, ZIP SHA-256 4aff4f3b3263a89d567a3505437d07e18bd1e657726cd0354e62ba15e77dcc36. Not a signed standalone installer.
- Every ZIP was downloaded, passed unzip integrity checks, and matched GitHub's recorded SHA-256. GitHub Admin/Staff signing steps succeeded. No physical device install test was done.
- Admin and Retailer candidate heads after these builds contain documentation/rules preparation or bridge test-only changes, not APK source modifications.
- Desktop mock tests: 3 passing suites covering mobile/desktop billing, stale update, role, stock shortage, duplicate protection, access, version policy, WhatsApp. Retailer bridge: 6 passing tests including ownership/linking and staff permission.
- Notification candidate: added 3 regression tests and non-deploying workflow; GitHub run 50535839133 passed. Tests use synthetic data only.

## Production blockers — DO NOT distribute as final
- Live desktop endpoint /api/staff/version responded {"error":"Unknown endpoint."} during this audit. Staff's mandatory version gate fails closed, so installing this candidate could block login. Deploy and verify compatible Worker and minimum-build policy BEFORE rollout.
- Mobile Receptionist billing uses opt-in authenticated Worker transaction; enable only after testing with isolated Firestore.
- The exact live production rules were successfully exported read-only into the PRIVATE Staff repository audit/firebase-rules-20261220 branch and verified against SHA-256 98703261e236277f37628bf99f33906bc5df2257877ed9adc2a2c581a04cb350. The guarded candidate also routes updates to one strict validator to avoid the emulator expression-limit failure seen on run 50536867214. Isolated Firestore Emulator run 50537034595 passed 5/5 synthetic tests: confirmation, confirmed edit roles, assignment and stock role, admin-only approval, final-billing repeat protection. Candidate is not deployed; reconcile missing/inconsistent final bill flags and pending automatic bills first. Do not deploy retailer staging rules into production.
- Live cross-role workflow, concurrent transactions on real infrastructure, retailer synchronization, FCM delivery, GPS/selfie retention and A4 printer output have not been verified end to end. Emulator verifies an isolated repeat transaction and payment approval; mock worker tests cover duplicate billing and stale data. No quota upgrade requested or made.
- Retailer release signing and a true Windows native installer remain unverified/not implemented; launcher is only a browser shortcut.
- Do not raise mandatory minimum build until the backend is live, signed updates are available, and device login is verified.

This is a tested release candidate, not production certification.

## Live dashboard checks
Firebase Spark (no-cost) confirmed in console. Cloudflare dashboards showed existing Desktop, Retailer bridge and Notification Worker deployments linked to their GitHub repositories, and usage 2,601 of 100,000 requests for the displayed UTC day. No plan, setting or deployed code changed.
