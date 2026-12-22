# Unique Agency coordinated release candidate — 20 Dec 2026

## Repository audit
- Admin: signed Android workflow, common A4 PDF, stock/order/payment collections; existing client transaction guards finalization flags.
- Staff: manual update and purchase dashboard actions already absent. Candidate adds mandatory version gate and native Receptionist finalization/confirmed editing via opt-in Worker endpoints. No direct stock writes added.
- Retailer: separate Firebase project unique-agency-retailer, linked to production through server-verified bridge. Preserve separation and UID-scoped projections; do not replace production rules with staging.rules. Current APK pipeline is debug, not permanent signed production distribution.
- Desktop: Cloudflare Worker + browser app (not Windows native installer). Candidate adds mobile endpoints, preserves browser pairing, version policy, common acknowledgement design.
- Notifications: final bill alert requires finalBillGenerated and stockDeducted, and not cancelled; existing event IDs deduplicate, payment notices only after approved/rejected.

## Safety and rollout
1. Review exact currently deployed Firestore rules, indexes, existing legacy invoice/stock flags and pending auto-bills; store rules with source and test with Emulator Suite. Production rules not present in supplied repositories.
2. In isolated projects run cross-role order booking, confirmation, confirmed editing, finalization vs concurrent retry, shortage rollback, payment collection and admin approval, delivery and retailer projection tests. Verify no stale/legacy invoices double deduct, and ledger reconciliation.
3. Verify current Cloudflare bindings, service account permissions, and available free quota. Do not deploy staging rules to production or paste keys in chat. Deploy version policy before Staff build; only raise minimum build after signed APK distributed. Mobile reception flag remains off until approved validation.
4. Verify signed Android build artifacts, install over previous releases on test devices (same signature), and print A4 single/multi-page. Retailer signing and actual Windows native packaging remain separate tasks.
5. No production database change, setting change, or deployment as part of this candidate.

## Tests
Worker mock tests cover role, pairing, stale data, stock shortage, duplicate finalization, native edit and version policy. WhatsApp setup/admin tests pass. Retailer bridge test requires Cloudflare Worker runtime; a plain Node runner cannot import cloudflare:workers. Full Flutter builds and end-to-end production test not verified locally.

## Live rules inspection (read-only)
Firebase Console was accessible and showed Spark (no-cost) and production collections:
orders, stock, stock_history, counters, payments, attendance, users, retailers, GPS,
notifications. The current deployed rules restrict payment review to Admin and
client stock/counter writes to Admin. However validOrderEdit and validCancellation
permit canAccessOrder for confirmed orders, including broad Salesman access.
See production-rules-hardening.md for the narrowly scoped proposed changes.
Do not publish until a backup and emulator review of legacy confirmed/final bills.
