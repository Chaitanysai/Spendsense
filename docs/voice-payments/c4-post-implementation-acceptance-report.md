# C4 — Post-Implementation Acceptance and Independent Review (2026-11-28)

**Scope:** read-only acceptance preparation for the already-integrated C4 Kotlin and Dart lanes. No implementation was restarted or recreated. No production source, test, build config, dependency lockfile, Git state, device or VM state was changed. The only file created is this report.

**Workspace:** `E:\Projects\Spendsense-voice-upi`. Baseline HEAD `d81e9be9f18467d4f597d058ab5af59ba7be2573`.

**Source documents:** `docs/voice-payments/spendsense-current-project-state-2026-11-28.md`, `docs/voice-payments/c4-upi-intent-implementation-report.md`.

## Phase status summary

| Phase | Status |
|---|---|
| Phase 1 — Freeze and verify | **PASS** |
| Phase 2 — Resolve missing C4-A acceptance conditions | **BLOCKED** — replacement checklist prepared and presented; human approval required before it can be used as the formal acceptance basis |
| Phase 3 — Missing regression evidence | **PASS** — three regression groups ran green; full suite retained the single known pre-existing failure (see note on test-generated screenshot side effects) |
| Phase 4 — C4-D independent review | **PASS-WITH-FINDINGS** via direct read-only review after all reviewer agents proved unavailable — see explicit independence caveat below |
| Phase 5 — C4-E device-readiness investigation | **PASS** (investigation completed; outcome: C4-E remains **BLOCKED** — no safe UPI test provider) |

No phase has been marked PASS on the strength of a written report alone where actual execution or an independent reviewer was required.

---

## Phase 1 — Freeze and verify: PASS

Verified read-only at the start of this task:

| Check | Result |
|---|---|
| HEAD | `d81e9be9f18467d4f597d058ab5af59ba7be2573` — matches baseline |
| Branch state | detached HEAD |
| Working-tree entries | **46** — matches the frozen state |
| Status fingerprint | SHA-256 of porcelain status = `d503d8cfa69ed3d84b09ef1de35058990e44a19101f76a3d809cf0207d2368d7` — **preserved exactly** |
| Composition | 36 tracked modified, 10 untracked, 0 deleted, 0 staged |
| Last commit | `d81e9be` 2026-11-03 `release: bump to 2.0.24+49 (#49)` — no new commits |
| Original workspace | `E:\Projects\Spendsense-dsh` untouched; broken Git metadata not repaired |

Six C4 additions all present and unchanged:

1. `android/app/src/main/kotlin/com/example/spendsense/UpiChannel.kt`
2. `android/app/src/main/kotlin/com/example/spendsense/UpiIntentBuilder.kt`
3. `android/app/src/main/kotlin/com/example/spendsense/UpiPaymentLauncher.kt`
4. `android/app/src/main/kotlin/com/example/spendsense/PackageManagerUpiAppResolver.kt`
5. `android/app/src/test/java/com/example/spendsense/` (JVM tests)
6. `android/app/build.gradle.kts` (authorized JUnit test dependency)

Both lanes remain integrated: `MainActivity.kt:26` keeps `spendsense/update`, `:32` registers `ContactsChannel`, `:34` registers `UpiChannel`, `:76`/`:83` forward activity result and destroy; `home_screen.dart:38`/`:921` exposes the payment-preparation entry point. No lane conflict or overlapping writer was found in this freeze check, consistent with the prior state-recovery audit. Existing files were not modified by this task.

---

## Phase 2 — Resolve missing C4-A acceptance conditions: BLOCKED (awaiting approval)

The original five CONDITIONAL-GO conditions **were not recovered** and are **not** reproduced, reconstructed or claimed here. The following is a **clearly labelled replacement acceptance checklist**, derived only from the security boundaries already documented in `c4-upi-intent-implementation-report.md` and from the current code.

**It must not be called the original C4-A checklist.** It is presented now for human approval and is **not** being used as the formal acceptance basis until that approval is given.

### Replacement Acceptance Checklist (RAC-1 … RAC-5)

#### RAC-1 — UPI identity integrity

- **Required behaviour:** The UPI ID is explicitly entered and confirmed by the user; it is never derived from a phone number, never fabricated, and no ambiguous recipient is silently selected.
- **Evidence already available:** `voice_payment_controller.dart` (`UpiIdStatus`, `missingDetails`, `canConfirm`, `confirm()`); `voice_payment_screen.dart` UPI ID entry/status display; executed UI test "a phone number never fills the UPI ID" (`sh_20cdd505…out` +16); historic real-device C2 test J PASS.
- **Missing evidence:** Human confirmation that no UI path can populate or carry over a VPA from contact data; an independent reviewer verdict; no real-contact run exists.
- **Pass/fail criteria:** PASS only if every launch requires `confirmedByUser` and no code path assigns `_upiId` from phone/contact data. FAIL if any auto-fill, derivation or silent selection exists.

#### RAC-2 — URI construction and native validation

- **Required behaviour:** Validate scheme/host, required params (`pa/pn/am/cu/tr`), `cu=INR`, amount and paise conversion, correct encoding, rejection of malformed/oversized/duplicate/unknown/credential-bearing values; no PIN or credential in the URI.
- **Evidence already available:** `upi_payment_request.dart` (validated construction, integer paise formatting, percent encoding); `UpiIntentBuilder.kt` (independent structural re-verification); real output: Kotlin 41/0 and 10/0, Dart voice 140 passed, including named invalid-input cases.
- **Missing evidence:** Independent reviewer verdict; no device-level check that a UPI app actually received/consumed the URI (depends on C4-E).
- **Pass/fail criteria:** PASS only if all listed checks are enforced in both Dart and Kotlin with green tests. FAIL if any validation can be bypassed or any credential-like key is accepted.

#### RAC-3 — Explicit user authorization boundary

- **Required behaviour:** An explicit user confirmation precedes the intent launch; the UPI app performs final authorization; SpendSense never requests/reads a PIN, simulates biometrics, uses accessibility automation, or auto-presses Pay/Submit.
- **Evidence already available:** `voice_payment_screen.dart:743–776` (acknowledgement checkbox + `Confirm details` calling `confirm()` then `launchPayment()`); `voice_payment_controller.dart:435–438` (launch only from `Phase.confirmed`); executed tests "nothing is launched before the details are confirmed" and "cancelling before confirming never launches".
- **Missing evidence:** Independent reviewer verdict; human validation that the button copy ("Confirm details") unambiguously communicates that a UPI app will open; no device-level boundary test (C4-E blocked).
- **Pass/fail criteria:** PASS only if no launch path exists without confirmed state and no automation/credential code exists. FAIL if launch can occur without the explicit action or if any unauthorized automation is present.

#### RAC-4 — Conservative external result classification

- **Required behaviour:** Launch failure distinct from payment failure; cancellation distinct; app-reported success is not settlement; ambiguous results remain unknown with `maybeCompleted`; no automatic retry; `verified` never becomes true from an untrusted callback.
- **Evidence already available:** `upi_result_classifier.dart` (`verified => false`, mismatch/conflict/missing → unknown); `voice_payment_controller.dart:474–488` (post-dispatch `launch_failed` becomes unknown); executed tests "a reported success is only awaited, never claimed as paid", "a closed app reads as cancelled", "an ambiguous answer stays unknown", "a result that arrives after cancel is not applied".
- **Missing evidence:** Real UPI app result-extra shapes unverified (no provider installed); independent reviewer verdict.
- **Pass/fail criteria:** PASS only if no path sets verified true, no auto-retry exists, and all ambiguity cases classify as unknown. FAIL otherwise.

#### RAC-5 — Transaction isolation and privacy

- **Required behaviour:** UPI intent launch and external callbacks never write a completed transaction; the bank-SMS pipeline remains the sole transaction writer; no contact name/number/VPA/URI is logged or sent to Gemini, Firestore, analytics or proxies; C2-H masked-phone rendering stays intact.
- **Evidence already available:** `git diff` shows no SMS or transaction-provider files modified; static inspection found no logging/network calls in C4 files; three masked render sites at `voice_payment_screen.dart:451,539,728`; executed test "only the launch is called: no transaction is written"; historic real-device privacy test K PASS.
- **Missing evidence:** C4-era command output for security 29 / SMS 72 / update 48 regressions (Phase 3); independent reviewer verdict; current device log capture (C4-E blocked).
- **Pass/fail criteria:** PASS only if no transaction write path exists, no sensitive-data egress/logging exists, and all three masked sites remain. FAIL if any write, transmission, raw sensitive log or unmasked render is found.

---

## Phase 3 — Missing regression evidence: PASS

Executed after explicit authorization with `E:\tools\flutter-3.47.8\flutter\bin\flutter.bat`, from `E:\Projects\Spendsense-voice-upi`, with `--no-pub` to avoid dependency changes. No test was skipped, weakened or re-written. Full command output and exit codes were captured to temp logs (outside the repository).

| Group | Command | Exit | Result | Log |
|---|---|---|---|---|
| Security | `flutter test --no-pub test/security_test.dart test/encrypted_ledger_security_test.dart test/export_privacy_test.dart` | **0** | `+29: All tests passed!` | `C:\Users\chait\AppData\Local\Temp\opencode\c4_phase3_security.log` |
| SMS permission + pipeline | `flutter test --no-pub test/sms_permission_flow_test.dart test/sms_pipeline_test.dart test/sms_content_policy_test.dart test/sms_body_retention_test.dart test/rejected_sms_test.dart test/rejected_sms_retention_test.dart` | **0** | `+72: All tests passed!` | `...\c4_phase3_sms.log` |
| Update service | `flutter test --no-pub test/update_service_test.dart test/update_provider_test.dart test/update_config_test.dart test/update_manifest_test.dart` | **0** | `+48: All tests passed!` | `...\c4_phase3_update.log` |
| Full suite | `flutter test --no-pub` | **1** | `+1451 -1: Some tests failed.` — only `test/premium_ui_test.dart: layout resilience the dashboard survives a large system text scale`, `RenderFlex overflowed by 66 pixels` | `...\c4_phase3_fullsuite.log` |

The three previously report-only counts (29 / 72 / 48) are now backed by real command output. The full-suite failure is the known pre-existing defect; it was preserved unchanged, not skipped or weakened.

**Test-generated working-tree side effect (not remediated):** the full-suite run modified six previously clean tracked screenshots:

- `docs/design-review/glass-refine/{deep-navy-tab0,deep-navy-tab2,midnight-tab0,midnight-tab2,plum-blush-tab0,plum-blush-tab2}.png` (mtimes 11/28 12:55–12:57).

No source file changed: the only code-file diffs remain the pre-existing C4 modifications (`build.gradle.kts`, `AndroidManifest.xml`, `MainActivity.kt`, `home_screen.dart`). HEAD is unchanged at `d81e9be`, staged count 0. However, status entries moved from **46 to 52** and the fingerprint changed from `d503d8cf…2368d7` to `2136740a…92b7e8` because of those six screenshots. They were **not restored**: restoration would alter Git working-tree state, which is outside the Phase 3-only authorization. This needs explicit authorization before any cleanup.

---

## Phase 4 — C4-D review: PASS-WITH-FINDINGS (direct review)

**Independence caveat.** Every OpenCode reviewer candidate was probed with a minimal readiness check before dispatch and all were unavailable: `agentrouter-gpt-6.1-sol` (`Model unavailable`), `agentrouter-gpt-6-astra` (`Model unavailable`), `agentrouter-gpt-5.6-sol` (`无可用渠道`), `oracle` (`ECONNREFUSED`, twice), `explorer` (`Free usage limit reached`), `designer` and `fixer` (`Model ... is not available`). With no external reviewer obtainable, the operator explicitly authorized continuing the analysis directly. **This review is therefore not an external independent review**; it is a read-only, evidence-backed review by the current agent, performed under that authorization. Any future external review remains a separate, still-open governance item.

Actual code was inspected (not only reports). Review areas and findings:

| Area | Verdict | Evidence |
|---|---|---|
| Kotlin/Dart channel contract | PASS | `MainActivity.kt:26,32,34` (three separate channels); `UpiChannel.kt:160`, `ContactsChannel.kt:135`, `upi_intent_bridge.dart:73`; methods `listUpiApps`/`launchPayment` match at `UpiChannel.kt:35-37` and `upi_intent_bridge.dart:91,120`; args `uri`/`package` at `UpiChannel.kt:64,69` and `upi_intent_bridge.dart:120-122`; result keys at `UpiChannel.kt:106-113,167` and `upi_intent_bridge.dart:141-152`; error codes agree at `UpiIntentBuilder.kt:20-23`, `UpiChannel.kt:155-157`, `upi_intent_bridge.dart:77-83` |
| UPI URI validation | PASS | `UpiIntentBuilder.kt:78-159` (scheme/host, userinfo/port/fragment/space, allowed keys only, duplicates and credential keys rejected, `pa` plain+regex, `cu=INR`, amount regex+integer paise+cap, ref regex, decoded name/note limits and control checks); `upi_payment_request.dart:33-95`; `UpiIntentBuilderTest.kt:27-33` asserts safe errors carry no URI/VPA/digits |
| Package resolution | PASS | `PackageManagerUpiAppResolver.kt:18-52` (`queryIntentActivities` on `upi://pay`, dedup, label fallback, `resolveActivity`, no extras); `UpiPaymentLauncher.kt:42-83` (package shape + installed-set membership or chooser only); `AndroidManifest.xml` `<queries>` for `upi`/`pay`, no `QUERY_ALL_PACKAGES` |
| Activity lifecycle / pending result | PASS with finding F-2 | `MainActivity.kt:76-85` forwards `onActivityResult` before `super` and clears on destroy; `UpiChannel.kt:29-30,58-92,101-125`; unique request code `0x5501` at `UpiChannel.kt:163`; whitelisted, truncated result payload at `UpiChannel.kt:106-113` |
| Cancellation / ambiguous outcomes | PASS | `upi_result_classifier.dart:54-121` (`verified => false` at :45; mismatch/conflict/missing → unknown+maybeCompleted); `voice_payment_controller.dart:219-228,474-488,503-525` (stale-result guard, post-dispatch launch failure → unknown, cancel/reset discard) |
| Duplicate-payment risk | PASS | `voice_payment_controller.dart:408-428` (fresh secure ref per launch), `:435-490` (single launch guard, no retry); no transaction write in any C4 file; executed test "only the launch is called: no transaction is written" |
| Privacy / sensitive data | PASS | `ContactsChannel.kt:14-25,63-74,127-141` (on-demand query only, caps, fixed generic errors, no logging); `contacts_bridge.dart:41-49,118-131` (raw platform messages dropped); `contact_models.dart:24-26` (`masked`); `voice_payment_screen.dart:451,539,728` (three masked sites); no network/Firestore/Gemini/log calls in C4 files |
| Transaction write isolation | PASS | `git diff` shows no SMS or transaction-provider files changed; bank-SMS pipeline untouched |
| C1–C3 regression safety | PASS | Three channels separate; C2-H masking intact; original parser/classifier files unchanged; confirmation flow preserved with launch added only after acknowledgement |

Findings (all non-blocking):

- **F-1 (Low, known/accepted):** process death during an in-flight launch loses the attempt (no pending store was authorized). Behaviour is conservative — no `verified` claim — but the user must check their bank. `UpiChannel.kt:29-30`, `voice_payment_controller.dart:435-490`.
- **F-2 (Low, unverified on device):** `UpiChannel.onDestroy()` returns early for configuration changes (`UpiChannel.kt:119`), so `pending` is not cleared or transferred on activity recreation; a restarted activity creates a fresh channel with no pending result. May leave a Dart call awaiting indefinitely. Not reproduced; no device runtime evidence exists.
- **F-3 (Info):** Kotlin UPI sources sit at the `com/example/spendsense/` package root rather than a `spendsense/upi/` sub-package. Channel name and behaviour are correct; no functional impact.
- **F-4 (Info):** a single `Confirm details` tap performs both confirmation and launch (`voice_payment_screen.dart:767-776`). Explicit disclosure at `voice_payment_screen.dart:271-273` and the acknowledgement checkbox at `:743-753` make the action explicit; assessed acceptable for RAC-3.

All five RAC criteria (RAC-1 … RAC-5) are **supported by code and evidence**. No Critical or High security issue was found; nothing justifies stopping C4.

---

## Phase 5 — C4-E device-readiness investigation: PASS (outcome: C4-E BLOCKED)

Read-only investigation performed; no device connection, APK installation, emulator start, intent launch or payment was attempted.

- No UPI provider app is installed on the previously used OnePlus 7T; the C4 report records a read-only `upi://pay` resolution returning "No activity found" and a package scan with no installed UPI application.
- No UPI simulator, sandbox provider or test UPI APK exists in the workspace or referenced documentation (searched `docs/*.md` and workspace APK listings). No unknown APK would be installed even if found.
- No real recipient details were used; all prior device probes used a synthetic VPA.

**Conclusion:** no safe test provider exists under the stated restrictions. **C4-E remains BLOCKED.** It can only be unblocked by an explicitly authorized, trusted UPI test provider on an isolated test device/profile with synthetic data — not by installing an unknown APK or using a real recipient.

---

## Human acceptance required

The replacement checklist in Phase 2 is presented for approval. Authorities still needed:

1. Approve (or reject/revise) RAC-1 … RAC-5 as the **replacement** formal acceptance basis — explicitly not the original C4-A conditions.
2. After that approval, authorize Phase 3 regression runs.
3. Decide whether an external independent review is still required now that a direct read-only review has been completed in the absence of any available reviewer agent.
4. Decide whether to pursue a safe UPI test provider for C4-E, or accept C4-E as permanently BLOCKED.

No further phase has been started. No formal C4 acceptance verdict has been issued.
