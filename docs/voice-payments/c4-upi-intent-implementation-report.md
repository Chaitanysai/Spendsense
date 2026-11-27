# C4 — Android UPI Intent Integration Report

- **Scope:** C4 implementation only. C1 validation/classification, C2 contacts bridge, C2-H masking and C3 confirmation flow are preserved.
- **Baseline:** detached HEAD `d81e9be9f18467d4f597d058ab5af59ba7be2573`; pre-existing 40 worktree entries preserved.
- **Status:** implementation, automated verification and device-readiness inspection complete; no real payment was initiated; no OTA/release action taken.

## Architecture and channel contract

- **Dart service:** `lib/services/voice_payment/upi_intent_bridge.dart` — `UpiIntentBridge` over `MethodChannel('spendsense/upi')`.
- **Kotlin bridge:** `UpiChannel.kt` registered in `MainActivity.kt` alongside (never inside) the unchanged `spendsense/update` OTA channel and `spendsense/contacts` channel.
- **Methods:**
  - `listUpiApps()` → `List<{package,label}>`; empty list on any failure.
  - `launchPayment({uri:String, package:String?})` → `{launched:bool, resultCode:int?, response:String?, status:String?, txnRef:String?, responseCode:String?}`.
  - Platform errors use only `invalid_uri`, `no_app`, `package_not_allowed`, `launch_failed`; Dart adds `unavailable` for a missing plugin. No URI, VPA, amount, note or exception message is carried in errors.
- **Activity result:** `MainActivity.onActivityResult` forwards request code `0x5501` to `UpiChannel` before `super`; a pending `MethodChannel.Result` is held only while an intent is in flight and is fail-cleared on `onDestroy` (except configuration changes).
- **Manifest:** added only `<queries>` with `VIEW` + `upi://pay` so Android 11+ package visibility works for `queryIntentActivities`. No permission, intent-filter or provider changes.
- **No new state store:** no pending-payment table/preferences was introduced. The existing bank-SMS pipeline remains the only transaction writer.

## Files created

| File | Purpose |
|---|---|
| `lib/services/voice_payment/upi_intent_bridge.dart` | Dart bridge, safe result/error mapping, `toOutcome()` for the C1 classifier |
| `test/voice_payment/upi_intent_bridge_test.dart` | 15 channel/result tests |
| `android/app/src/main/kotlin/.../UpiIntentBuilder.kt` | Pure-Kotlin verification of the already-built URI |
| `android/app/src/main/kotlin/.../UpiPaymentLauncher.kt` | Injectable, ordered launch decision |
| `android/app/src/main/kotlin/.../PackageManagerUpiAppResolver.kt` | Package visibility/resolution and `startActivityForResult` |
| `android/app/src/main/kotlin/.../UpiChannel.kt` | MethodChannel, pending result, whitelisted result fields |
| `android/app/src/test/java/com/example/spendsense/UpiIntentBuilderTest.kt` | 41 JVM unit tests |
| `android/app/src/test/java/com/example/spendsense/UpiPaymentLauncherTest.kt` | 10 JVM unit tests with fake resolver |

## Files modified

| File | Change |
|---|---|
| `lib/services/voice_payment/voice_payment_controller.dart` | Injectable bridge/classifier; ref minting; launch only from confirmed state; conservative result storage; stale-result guard; no persistence or retry |
| `lib/screens/voice_payment_screen.dart` | Final confirmation triggers launch; `_Done` shows conservative outcome; all C2-H masked-phone sites and `vp_*` keys unchanged |
| `test/voice_payment/voice_payment_ui_test.dart` | New UPI launch widget tests; existing assertions retained |
| `android/app/src/main/kotlin/.../MainActivity.kt` | Register UPI channel; forward `onActivityResult`/`onDestroy`; OTA code otherwise unchanged |
| `android/app/src/main/AndroidManifest.xml` | `<queries>` block only |
| `android/app/build.gradle.kts` | Added only `testImplementation("junit:junit:4.13.2")` (explicitly authorized) so Kotlin tests run in a normal build |

## URI construction and validation

- `UpiPaymentRequest` (C1, unchanged) is the single source of truth: validated VPA regex, amount `1..10,000,000` paise with exact two-decimal integer formatting, optional note ≤50, name ≤50, reference `^[A-Za-z0-9]{8,35}$`, and `upi://pay` with `pa/pn/am/cu=INR/tn/tr`.
- A fresh reference is minted per launch: `SS` + UTC `yyyyMMddHHmmss` + 8 hex chars from `Random.secure()` (24 chars). It is captured locally so cancel/reset cannot cause a late result to be applied to a different request, and is never reused.
- Kotlin `UpiIntentBuilder` verifies the exact string Dart built without re-serialising it: scheme `upi`, host `pay`, no userinfo/port/fragment/raw space/raw `#`, no extra path, no duplicate or unknown query keys, no credential-like keys, `pa` plain (no `%`) and regex-valid, `cu == INR`, amount regex + cap, reference regex, decoded note ≤50 and control-free. The intent carries only the original URI — no extras, no `FLAG_ACTIVITY_NEW_TASK`.
- A supplied package is accepted only if it is a well-formed package name *and* present in the resolved `upi://pay` target set; otherwise `package_not_allowed`. No app → `no_app`. Any exception → `launch_failed`.

## Security and privacy

- No PIN request/read/storage/transmission, no biometric automation, no accessibility automation, no auto-press of Pay/Submit, no background launch, no retry after uncertain outcomes.
- SpendSense never writes a completed transaction; only the bank-SMS reconciler can verify/settle.
- Contact names/numbers and UPI identity stay local to the launch path; the masked-phone render sites from C2-H are untouched. No URI/VPA/amount/note is logged; error detail is a fixed safe code/message. No assistant/Firestore/analytics transmission was added.
- OTA channel methods, FileProvider, signing, certificate pins, version and OTA configuration were not modified.

## Payment result classification

- The C1 `UpiResultClassifier` is reused unchanged: launch failure → failure; ref mismatch, conflicting status/code, missing status and unrecognized statuses → unknown with `maybeCompleted: true`; cancelled/pending/failure remain conservative. `UpiClassification.verified` is always `false`.
- No application-reported result is treated as bank settlement; UI copy says to check the bank. A result arriving after cancel/reset is dropped by a local launch-sequence guard.

## Test evidence (commands, results)

Environment: local Flutter **3.47.8 / Dart 3.13.7**, JDK 17, Gradle 8.14 wrapper distro, Android SDK on Windows; no dependency update other than the authorized JUnit test dependency.

| Command | Result |
|---|---|
| `flutter analyze --no-pub` | exit 0 — No issues found |
| `flutter test test/voice_payment/` | exit 0 — **140 passed**, 0 failed |
| `flutter test test/security_test.dart test/encrypted_ledger_security_test.dart test/export_privacy_test.dart` | exit 0 — **29 passed** |
| `flutter test test/sms_permission_flow_test.dart test/sms_pipeline_test.dart test/sms_content_policy_test.dart test/sms_body_retention_test.dart test/rejected_sms_test.dart test/rejected_sms_retention_test.dart` | exit 0 — **72 passed** |
| `flutter test test/update_service_test.dart test/update_provider_test.dart test/update_config_test.dart test/update_manifest_test.dart` | exit 0 — **48 passed** |
| `flutter test` (full suite) | exit 1 — **1451 passed, 1 failed** — `test/premium_ui_test.dart: layout resilience the dashboard survives a large system text scale` (`RenderFlex overflowed by 66 pixels`). Pre-existing and unrelated (home dashboard only); not skipped, hidden or weakened. |
| `gradle :app:testDebugUnitTest --tests 'com.example.spendsense.*'` | exit 0 — `UpiIntentBuilderTest` 41/0, `UpiPaymentLauncherTest` 10/0 |
| `flutter build apk --debug` | exit 0 — APK `build/app/outputs/flutter-apk/app-debug.apk`, 178,850,594 bytes; only Gradle/AGP deprecation warnings |

Dart coverage includes: valid request, missing/malformed UPI ID, zero/negative/max amount, invalid currency (rejected by construction), empty/oversized note, encoded special characters, invalid reference, invalid/missing params, confirmation-before-launch, cancel-no-launch, edit-invalidates-confirmation, launch failure, cancelled vs success, unknown stays unknown, stale result after cancel, fresh ref per launch, no transaction write, and no raw platform text in the UI.

Kotlin coverage includes: argument validation, URI structure/scheme/host, amount decimals/overflow, credential and duplicate keys, package validation, no compatible app, successful launch, launch exception, malformed request and safe-error assertions.

## Real-device findings and limitations

- Wireless ADB device: OnePlus 7T (`HD1901`), Android 17 / API 37; private endpoint/identifiers not recorded here.
- Read-only resolution with a synthetic VPA and full `upi://pay` query returned **No activity found**; package scan found **no installed UPI application**.
- Therefore no safe launch/result path exists on the device: no APK was installed for C4 runtime validation, no intent was launched, and no payment was attempted. Kotlin `UpiChannel` runtime wiring (Bundle/Uri/PackageManager) remains unverified on-device; JVM tests cover the decision logic with a fake resolver.
- The merged manifest was checked in the Kotlin lane and contains the expected `<queries>` block.

## Known issues

- The pre-existing `premium_ui_test.dart` large-text-scale dashboard overflow remains; unrelated to C4.
- No device-side UPI provider is available, so real app result-extra shapes remain unverified.
- `voice_command_parser.dart` received whitespace-only formatter reflow during implementation; no behavior change. (Restore of the exact original bytes was not available; flagged rather than hidden.)
- Process death during an in-flight launch loses the attempt in memory (no pending store was authorized). The UI still tells the user to check their bank; no `verified` claim is made.

## Git integrity

HEAD `d81e9be` (detached) is unchanged. All **40** pre-flight status entries are still present with no missing or altered pre-existing work. Current status has **46** entries and fingerprint `d503d8cf…36d7`; the six additional entries are intentional C4 additions (four Kotlin source files, `android/app/src/test/`, and the authorized `android/app/build.gradle.kts` test dependency). Dart/C4 docs additions live inside directories that were already untracked at baseline, so they do not add porcelain entries. Six tracked glass-refine screenshots regenerated by the full test suite were restored from HEAD. No commits, pushes, merges, branch switches, stashing, resets, version/signing/OTA changes, release or publication. The original workspace `E:\Projects\Spendsense-dsh` was not touched.

**Explicit confirmation: no real UPI payment, payment authorization, PIN entry or OTA publication was performed.**
