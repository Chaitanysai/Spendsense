# SpendSense C4 — Phase 3 Regression Evidence

**Authorization:** Phase 3 regression testing only. No source, Git-state, dependency,
OTA or payment action was taken.
**Date:** 2026-11-28
**Workspace:** `E:\Projects\Spendsense-voice-upi`

This document records regression *evidence*. It is **not** C4 acceptance.
Phase 4 independent review and Phase 5 device readiness remain separate gates.

---

## 1. Baseline verification

Verified before any test command, from the workspace root.

| Check | Required | Observed | Result |
|---|---|---|---|
| HEAD | `d81e9be9f18467d4f597d058ab5af59ba7be2573` | `d81e9be9f18467d4f597d058ab5af59ba7be2573` | PASS |
| Working-tree fingerprint | `d503d8cfa69ed3d84b09ef1de35058990e44a19101f76a3d809cf0207d2368d7` | identical | PASS |
| Status entries | 46 | 46 | PASS |
| Staged changes | 0 | 0 | PASS |

**Fingerprint derivation (recorded so the next phase can reproduce it):**

```
git status --porcelain=v1            # 46 lines
sha256( UTF-8( join(lines, "\n") ) )  # no trailing newline
= d503d8cfa69ed3d84b09ef1de35058990e44a19101f76a3d809cf0207d2368d7
```

For reference, the nearby but non-matching variants observed: with a trailing newline
`852be558…`, joined with CRLF `4ac5e825…`, empty input `e3b0c442…` (SHA-256 of empty).
The no-trailing-LF form is the one that matches the stated baseline.

A repeated pre-run recheck immediately before Group 1 returned the same HEAD,
46 entries, the same fingerprint, and 0 staged.

### 1.1 Baseline composition (46 entries)

- 36 modified tracked files: `android/app/build.gradle.kts`,
  `android/app/src/main/AndroidManifest.xml`,
  `android/app/src/main/kotlin/com/example/spendsense/MainActivity.kt`,
  28 regenerated `docs/design-review/glass-refine/screens/*.png`,
  `lib/screens/home_screen.dart`, and 7 platform generated plugin registrants.
- 10 untracked entries: five Kotlin main sources under
  `android/app/src/main/kotlin/com/example/spendsense/`, `android/app/src/test/`,
  `docs/voice-payments/`, `lib/screens/voice_payment_screen.dart`,
  `lib/services/voice_payment/`, `test/voice_payment/`.

---

## 2. Toolchain

`flutter` and `dart` are **not on `PATH`** in this environment. The SDK was located on
disk and invoked by absolute path; no installer, upgrade or `pub get` was run.

| Item | Value |
|---|---|
| SDK path | `E:\tools\flutter-3.47.8\flutter\bin\flutter.bat` |
| Flutter | 3.47.8, channel stable, framework revision `737ba8f885` (2026-10-22) |
| Dart | 3.13.7 |
| Java | `C:\Program Files\Microsoft\jdk-17.0.20.101-hotspot\bin\java.exe` |
| `.dart_tool` SDK stamp | `3.47.8` |

`flutter test` resolves packages from the existing `.dart_tool/package_config.json`.
No `flutter pub get` was executed, so `pubspec.lock` and `pubspec.yaml` were not touched.

Raw log root (outside the repository):
`C:\Users\chait\AppData\Local\Temp\opencode\c4-phase3-regression\`

---

## 3. Group 1 — Security tests

**Command (exit 0):**

```
flutter test test/security_test.dart test/encrypted_ledger_security_test.dart \
  test/export_privacy_test.dart test/services/secure_storage_service_test.dart \
  test/account_deletion_test.dart
```

**Files exercised:**

| File | Scope |
|---|---|
| `test/security_test.dart` | Core security guards |
| `test/encrypted_ledger_security_test.dart` | Encrypted ledger activation, rollback, interrupted-migration recovery |
| `test/export_privacy_test.dart` | Export privacy surface |
| `test/services/secure_storage_service_test.dart` | API-key storage: absent, set/get, trim, delete-on-empty, clear, getters, integrity |
| `test/account_deletion_test.dart` | Delete-before-local-data ordering, failed-delete safety, stale session, re-auth |

**Result:** exit 0, **41 passed, 0 failed, 0 skipped**. Terminal line
`00:01 +41: All tests passed!`; zero `(skipped)` markers.

Raw log: `c4-phase3-regression\g1-security.log` (12,866 bytes).

**Scope note:** `test/services/secure_storage_service_test.dart` and
`test/account_deletion_test.dart` are additions to the three-file security command
recorded in earlier C4 reports. They were added because they verify credential
handling and account-deletion data-safety, which fall inside "security tests".
Earlier reports' narrower run (29 tests) is a subset of this one.

**Known non-issue carried forward:** `test/security/` is not a directory in this
snapshot; the file is `test/security_test.dart`. The earlier "1 load error" was a
report path typo, not a product defect.

---

## 4. Group 2 — SMS pipeline tests

**Command (exit 0):**

```
flutter test test/sms_permission_flow_test.dart test/sms_pipeline_test.dart \
  test/sms_content_policy_test.dart test/sms_body_retention_test.dart \
  test/rejected_sms_test.dart test/rejected_sms_retention_test.dart \
  test/smart_parser_test.dart test/money_parser_test.dart \
  test/resync_safety_test.dart
```

**Files exercised:**

| File | Scope |
|---|---|
| `test/sms_permission_flow_test.dart` | SMS permission request flow |
| `test/sms_pipeline_test.dart` | End-to-end SMS ingest → filter → ledger |
| `test/sms_content_policy_test.dart` | Content filter policy |
| `test/sms_body_retention_test.dart` | Raw body retention rules |
| `test/rejected_sms_test.dart` | Rejected-SMS handling |
| `test/rejected_sms_retention_test.dart` | Rejected-SMS retention |
| `test/smart_parser_test.dart` | Transaction parsing from message text |
| `test/money_parser_test.dart` | Amount extraction |
| `test/resync_safety_test.dart` | Empty-cache/clear-all resync safety |

**Result:** exit 0, **94 passed, 0 failed, 0 skipped**. Terminal line
`00:02 +94: All tests passed!`; zero `(skipped)` markers.

Raw log: `c4-phase3-regression\g2-sms-pipeline.log` (41,388 bytes).

**Scope note:** the six files named in earlier C4 reports are included unchanged
(72 tests). `smart_parser_test.dart`, `money_parser_test.dart` and
`resync_safety_test.dart` were added because they sit directly on the SMS parse and
resync path; they account for the remaining 22 tests.

---

## 5. Group 3 — Update-service tests

**Command (exit 0):**

```
flutter test test/update_service_test.dart test/update_provider_test.dart \
  test/update_config_test.dart test/update_manifest_test.dart \
  test/ota_pin_extraction_test.dart test/auto_sync_test.dart \
  test/sync_write_batching_test.dart
```

**Files exercised:**

| File | Scope |
|---|---|
| `test/update_service_test.dart` | Update download/staging service |
| `test/update_provider_test.dart` | Update state provider |
| `test/update_config_test.dart` | Update configuration parsing |
| `test/update_manifest_test.dart` | OTA manifest validation |
| `test/ota_pin_extraction_test.dart` | OTA PIN extraction |
| `test/auto_sync_test.dart` | Auto-sync lifecycle |
| `test/sync_write_batching_test.dart` | Batched sync writes and failure visibility |

**Result:** exit 0, **83 passed, 0 failed, 0 skipped**. Terminal line
`00:01 +83: All tests passed!`; zero `(skipped)` markers.

Raw log: `c4-phase3-regression\g3-update-service.log` (25,274 bytes).

**Scope note:** the four update files named in earlier reports (48 tests) are
included unchanged. The three sync-path files were added because OTA installation
and sync both write to the ledger; they account for the remaining 35 tests.

No OTA was published, installed, or PIN-verified as a device action. Only the
in-process unit tests ran.

---

## 6. Failures, skips and environmental limitations

| Item | Status |
|---|---|
| Failures across all three groups | **None.** 218 tests, 0 failed |
| Skipped tests | **None.** Zero skip markers in all three logs |
| `flutter`/`dart` on `PATH` | Absent; SDK invoked by absolute path (recorded in §2) |
| Package resolution | Used existing `.dart_tool`; no `pub get`, no lockfile change |
| Android JVM (Kotlin) tests | **Not in scope of this Phase 3 run**; they are not one of the three required groups. Previously reported 41/0 and 10/0 in the implementation report |
| KVM/server-absent to note | n/a — Flutter unit tests are pure-Dart |
| Device/emulator execution | Not performed; Phase 5 responsibility |
| Full suite (`flutter test`) | **Not run**; outside the three required groups. The known pre-existing failure `test/premium_ui_test.dart` (large-text `RenderFlex` overflow, 66 px) was **not reproduced or modified here** — it is preserved as a separate known issue per the brief |

**Screenshot side effect:** nothing to report. The full suite (which regenerates
`docs/design-review/glass-refine/screens/*.png`) was deliberately not run, and the
final fingerprint confirms the 28 screenshot entries are unchanged from baseline.

---

## 7. Final Git-state comparison

Rechecked after all groups finished.

| Check | Baseline | Final | Result |
|---|---|---|---|
| HEAD | `d81e9be9f18467d4f597d058ab5af59ba7be2573` | `d81e9be9f18467d4f597d058ab5af59ba7be2573` | UNCHANGED |
| Branch | detached at `d81e9be` | detached at `d81e9be` | UNCHANGED |
| Status entries | 46 | 46 | UNCHANGED |
| Fingerprint | `d503d8cf…2368d7` | `d503d8cfa69ed3d84b09ef1de35058990e44a19101f76a3d809cf0207d2368d7` | UNCHANGED |
| Staged changes | 0 | 0 | UNCHANGED |

**Test execution created no repository changes.** No tracked file, staged path,
dependency or lockfile was modified. `test/` and `docs/voice-payments/` did not gain
new porcelain entries from test runs.

### 7.1 The one deliberate write in this phase

This report file itself —
`docs/voice-payments/c4-phase-3-regression-evidence.md` — is the sole authorized
write, required by the Phase 3 deliverable. Its parent directory was **already
untracked** in the baseline (`?? docs/voice-payments/`), so adding a file inside it
does **not** change the porcelain entry count or the §1 fingerprint. This is stated
explicitly so the unchanged fingerprint is not mistaken for "nothing was written".

---

## 8. Group verdicts

| # | Regression group | Command | Exit | Passed | Failed | Skipped | Verdict |
|---|---|---|---:|---:|---:|---:|---|
| 1 | Security tests | `flutter test` × 5 files | 0 | 41 | 0 | 0 | **PASS** |
| 2 | SMS pipeline tests | `flutter test` × 9 files | 0 | 94 | 0 | 0 | **PASS** |
| 3 | Update-service tests | `flutter test` × 7 files | 0 | 83 | 0 | 0 | **PASS** |

Totals: **218 passed, 0 failed, 0 skipped**, all three commands exit 0.

---

## 9. What this evidence does not establish

- No formal C4 acceptance. This is Phase 3 regression evidence only.
- Phase 4 independent review is still outstanding.
- Phase 5 device readiness is still outstanding: no UPI provider was present, no
  intent was launched, and no OTA was installed.
- Android Kotlin JVM tests and the full suite were not part of this run.
- The pre-existing `premium_ui_test.dart` large-text overflow remains an open,
  separately tracked known issue; nothing here changed or verified its fix.
