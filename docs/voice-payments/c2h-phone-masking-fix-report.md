# C2-H — Phone number privacy correction (focused change report)

- **Scope:** make the existing phone-masking convention consistent on all three C2 voice-payment surfaces.
- **Baseline:** detached HEAD `d81e9be9f18467d4f597d058ab5af59ba7be2573`; pre-existing 40 worktree entries preserved.
- **Outcome:** fix implemented with regression proof; **stopped for independent review**. No install, publish, OTA, commit or C4 work.

## Root cause

`ContactPhone.lastFour` and the inline `'•••• $lastFour'` convention were already used by the contact-results list, but two later render sites used the raw normalized `ContactPhone.number`:

- recipient details: `Text('Phone ${p.number}')`
- payment review: `_Row('Phone', r.contact!.phones.first.number)`

This produced a real-device FAIL of C2 runtime test H even though the search list was masked.

## Modified files

| File | Change |
|---|---|
| `lib/services/voice_payment/contact_models.dart` | Added `ContactPhone.masked => '•••• $lastFour'` as the single display form. `number` remains unchanged in memory for the existing workflow. |
| `lib/screens/voice_payment_screen.dart` | All three render sites now use `masked`: results list, recipient details and payment review. |
| `test/voice_payment/voice_payment_ui_test.dart` | Added 4 regression tests in a `phone number masking` group; updated one obsolete assertion that expected the full number in the details card to expect the masked form instead. |

No contact lookup, permission handling, UPI/payment behaviour, Firebase auth, SMS processing, transaction storage, signing, versioning, OTA or unrelated UI was touched.

## Test evidence

Environment: Instabox isolated Flutter **3.47.5** / Dart **3.13.4**, JDK 17, unchanged dependency lockfile, `flutter test` / `flutter analyze --no-pub`.

**RED (before production change):** focused group `phone number masking` → **1 passed, 3 failed**. Failures were exactly the missing behaviour:
- `recipient details never show the full number` — expected `Phone •••• 3210`
- `payment review never shows the full number` — no masked text in `vp_summary`
- `masking holds for Indian and international formats` — no masked widget for raw `9876543210`
- (the results-list test already passed, confirming the convention existed there)

**GREEN (after production change):**

| Command | Result |
|---|---|
| `flutter test test/voice_payment/voice_payment_ui_test.dart --plain-name 'phone number masking'` | **4/4 passed** |
| `flutter test test/voice_payment/` | **110 passed**, 0 failed |
| `flutter test test/security_test.dart test/encrypted_ledger_security_test.dart test/export_privacy_test.dart` | **29 passed**, 0 failed |
| `flutter test test/sms_permission_flow_test.dart test/sms_pipeline_test.dart test/sms_content_policy_test.dart test/sms_body_retention_test.dart test/rejected_sms_test.dart test/rejected_sms_retention_test.dart` | **72 passed**, 0 failed |
| `flutter analyze --no-pub` | **No issues found** |
| `flutter test` (full project suite) | **1421 passed, 1 failed** |

The single full-suite failure is `test/premium_ui_test.dart: layout resilience — the dashboard survives a large system text scale` (`RenderFlex overflowed by 66 pixels`). It was reproduced on a reverted copy of the two production files (identical failure), so it is **pre-existing and unrelated** to this change. No assertion was weakened or skipped to hide it.

Formats covered by the parameterised regression test: `9876543210` (Indian 10-digit), `09876543210` (Indian leading-zero), `+919876543210` (Indian E.164), `98765 43210` (spaced) and `+14155552671` (international). In every case the UI shows only the last four digits and the normalized full number appears nowhere; the internal `number` value is still available to the workflow.

No UPI ID is derived from the phone number; the existing UPI tests (`a phone number never fills the UPI ID`, review status `Missing`) remain green.

## Integrity

Windows Git HEAD, branch and status fingerprint were recorded before and after the change and remain identical (`d81e9be`, detached, 40 entries, fingerprint prefix `102dbbec`). All pre-existing uncommitted files are preserved; no commit, push, merge, release, signing/version/OTA change or device installation was performed.
