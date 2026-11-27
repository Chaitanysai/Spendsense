# Voice-driven UPI payment preparation: audit and plan

Status: Phase A (audit) and Phase B (design proposal). No source files were modified. This is the only file added.

## 1. Audit findings

### 1.1 Environment and Git

| Item | Finding |
| --- | --- |
| App version | `2.0.24+49` (`pubspec.yaml`) |
| Git | `.git` is a worktree pointer to `/mnt/e/Projects/Spendsense/app/.git/worktrees/Spendsense-dsh`. That path is not reachable from my sandbox, so I could not read the branch name, status or log. **Unverified.** |
| Other worktrees present | `.agents/worktrees/{design,security,spendsense-premium-redesign}`. These are separate checkouts and are not touched. |
| Toolchain in my sandbox | `git` and `java` only. **No Flutter or Dart SDK**, so I cannot run `flutter test`, `flutter analyze` or a Gradle build. Every "tested" claim would have to come from you running commands on your machine. |

### 1.2 Stack

- Flutter, Dart `>=3.0.0 <4.0.0`, `provider` for state (`TransactionProvider`, `AuthProvider`, `PeriodProvider`, `ThemeProvider`, `PlannerProvider`, `UpdateProvider`, `SoundProvider`). Navigation uses plain `Navigator` with `AppPageRoute`; there is no router package.
- Storage: `sqflite` (`spendsense_v2.db`, schema version 2, one `transactions` table) plus an encrypted ledger cache (`LedgerEncryptionService`, AES-GCM via `cryptography_flutter`), `shared_preferences`, `flutter_secure_storage`. Firebase Auth and Firestore sync exist (`services/sync`).
- Android: single `MainActivity.kt` with one `MethodChannel`, `spendsense/update`, used only for OTA (APK signature read, install-permission routing, installer launch). The channel pattern is the one to copy.
- `minSdk`/`targetSdk` come from `flutter.*` values. Package id `com.example.spendsense`.

### 1.3 Existing capabilities relevant to this feature

| Capability | State |
| --- | --- |
| Voice / speech recognition | **None.** No plugin, no `RECORD_AUDIO`. |
| Contacts | **None.** No `READ_CONTACTS`. `permission_handler ^11.3.0` is already a dependency (used for SMS) and supports contacts. |
| UPI initiation | **None.** No `upi://` intent, no `<queries>` block in the manifest. |
| Existing MethodChannel | `spendsense/update` only. |
| Manifest permissions | `INTERNET`, `READ_SMS`, `POST_NOTIFICATIONS`, `REQUEST_INSTALL_PACKAGES`. Each one is justified in a manifest comment, and unused ones were deliberately removed. A new permission needs the same written justification. |
| Assistant | `services/assistant/*` has a local intent parser plus a Gemini proxy client. It answers questions about the ledger. It must stay out of the payment path. Contact names and UPI IDs must never be sent to it. |
| Money handling | Integer paise everywhere (`amountMinor`), `parseRupeesToPaise` rejects floats. The feature must use the same type. |

### 1.4 Transactions and SMS pipeline

- `TransactionModel` fields include `id`, `amountMinor`, `type`, `merchant`, `reference`, `source` (`SMS-Parser`, `SMS-AI`, `Manual`, `Email-Gmail`), `confidence`, `needsReview`, `syncId`, `updatedAtMs`.
- `SmartParser` already extracts the UPI reference (`upi ref|utr|txn id`, regex at `smart_parser.dart:311`) and the payee VPA (`:434`). That is the key we can reconcile on.
- `docs/spending-semantics.md` fixes the meaning of "spent": expense, not excluded, in period. Pending or failed payments are "not modelled; only parsed completed transactions exist". SMS ingestion is idempotent by message id.
- `financial_integrity_fix_test`, `spending_reconciliation_test`, `sms_pipeline_test` and `overview_kpi_regression_test` guard the numbers.

### 1.5 Design system

`DESIGN.md` is normative: 4dp scale, 20dp page inset, `IconWell` 40/20 with 48dp targets, 4.5:1 contrast, `AppSheet`, `AppDialog`, `AppButton`, `AppListRow`, `AppSurface`, `app_states.dart`. The home action dock (`home_action_dock.dart`) is the natural entry point.

### 1.6 Release and security controls (must not change)

- OTA: HTTPS-only manifest, SHA-256 of the APK, package name check, **pinned signer certificate** (`lib/config/update_config.dart`), version monotonicity, user confirmation in the system installer. Publishing is a two-job workflow (`ota-publish.yml`) with a deploy confirmation gate.
- Release signing has no debug fallback (`build.gradle.kts`).
- Backups disabled; encrypted ledger; `tool/scan_apk_secrets.py`; `pr-security.yml`.
- Tests: about 137 files under `test/` plus `integration_test/ledger_crypto_device_test.dart`. Baseline pass count is **unknown** because I cannot run them.

## 2. Risks that shape the design

1. **A phone number is not a UPI ID, and there is no public API that maps one to the other.** `upi://pay` requires `pa` (the payee VPA). Without a VPA we cannot pre-fill a payment.
2. **P2P deep links are unreliable.** UPI deep links were designed for merchants. Several apps (Google Pay and PhonePe in particular) can decline or limit payments to personal VPAs launched through an intent, with a "can't process for security reasons" style error. This must be checked on a real device per app. I will not claim compatibility until then.
3. **Intent results are not proof of payment.** Responses differ by app: some return `Status=SUCCESS`, some `Success`, some `SUBMITTED`, some return nothing. Some return `RESULT_CANCELED` after a successful payment.
4. **Double counting.** If the voice flow wrote a transaction row, the bank SMS would later create a second one.
5. **Android 11+ package visibility.** Without a `<queries>` entry for the `upi` scheme, discovery of installed UPI apps silently returns nothing.
6. **Privacy.** Contacts are personal data. Read only matching contacts on demand, never bulk-load, never sync to Firestore, never send to the assistant proxy or log.

## 3. Proposed architecture

```
Dock/mic control -> VoiceCaptureService  (native RecognizerIntent, en-IN)
   -> VoiceCommandParser     (pure Dart, deterministic, paise out)
   -> ContactResolver        (Kotlin ContentResolver, query by name only)
   -> RecipientResolver      (contact -> VPA from local confirmed book, else manual entry)
   -> PaymentPreparation     (validated PaymentRequest, transaction ref `tr`)
   -> Confirmation screen    (name, VPA, amount, note, chosen UPI app)
   -> UpiIntentBridge (Kotlin, channel `spendsense/upi`)  -> installed UPI app
   -> UpiResultClassifier    (success|failure|cancelled|pending|unknown)
   -> PendingPaymentStore    (separate table/prefs, NOT `transactions`)
   -> Reconciler             (match later bank SMS by amount + ref/VPA + time window)
```

### 3.1 Key decisions and trade-offs

| Decision | Choice | Alternative and why not |
| --- | --- | --- |
| Speech | Native `RecognizerIntent` through a Kotlin channel. No new Dart dependency and **no `RECORD_AUDIO` permission**. | `speech_to_text` plugin gives an in-app listening UI but adds a dependency and a microphone permission. Choose it if you want the inline waveform/listening state. |
| Contacts | Kotlin `ContentResolver` query by display name, plus `READ_CONTACTS` through the existing `permission_handler`. | `flutter_contacts` adds a dependency that reads far more than needed. |
| UPI ID | Never derived from a phone number. A VPA comes from (a) a VPA the user typed or pasted once and marked "confirmed for this contact", stored locally in secure storage keyed by contact id, or (b) if none exists, the user is offered to open their UPI app's own "pay to contact" screen with no amount pre-filled. | Guessing `number@bank` handles would risk paying a stranger. Rejected. |
| Recording the payment | Intent outcome goes to a **separate pending-payments store**. The `transactions` table is never written from the intent. When the bank SMS arrives, the existing pipeline creates the one and only row, and the reconciler annotates it (recipient label, note). | Writing a row at launch time guarantees double counting. Rejected. |
| "Success" semantics | The intent can yield "reported success, unverified". "Verified" only after SMS reconciliation. | Trusting `Status=SUCCESS` would violate rule 9. |
| Retries | No automatic retry. After an unknown or pending result the UI blocks "pay again" for that request until the user explicitly starts a new one, with a duplicate warning. | |
| LLM | Not used. Deterministic parser only. | |

### 3.2 Native bridge surface (`spendsense/upi`)

- `listUpiApps()` queries `ACTION_VIEW` on `upi://pay` through `PackageManager` and returns `{package, label}`.
- `launch({package, uri})` runs `startActivityForResult` and returns the raw `resultCode` and `data` extras (`response`, `Status`, `txnId`, `txnRef`, `responseCode`), unmodified. Classification happens in Dart so it is unit-testable.
- The URI is built in Dart from a validated `PaymentRequest` and passed as one string. Kotlin re-validates scheme, host `pay`, and that `pa` is present and `cu=INR`. It rejects everything else.
- Manifest additions: `<queries><intent><action android:name="android.intent.action.VIEW"/><data android:scheme="upi" android:host="pay"/></intent></queries>`, plus `READ_CONTACTS`. No other permission.

### 3.3 Parameters

`pa` (VPA, regex-validated), `pn` (contact name, URL-encoded), `am` (two-decimal rupees formatted from paise, no float math), `cu=INR`, `tn` (note, trimmed to a conservative length, encoded), `tr` (our unique request id). We do not send `mc`, and we never claim merchant status.

### 3.4 Parser scope

Handles "send/pay/transfer/give" verbs, "rupees/rs/₹", digits, comma grouping, decimals, spoken numbers ("five hundred", "twelve hundred", "two thousand five hundred", "one lakh"), "to NAME", "to the contact named NAME", "for NOTE". Returns a structured result or a typed ambiguity (`MissingAmount`, `MissingRecipient`, `AmbiguousAmount`). It never defaults a value. Amounts above a configurable ceiling or equal to zero are rejected.

## 4. Phased plan

| Phase | Work | Gate to proceed |
| --- | --- | --- |
| C1 | `VoiceCommandParser` and models with unit tests | pure Dart tests pass |
| C2 | Contact channel, permission flow, resolver with unit and widget tests | tests pass |
| C3 | Prepare/confirm UI in the existing design system | widget tests pass |
| D | `UpiIntentBridge`, URI builder, result classifier | URI/classifier tests pass, manual device check |
| E | Pending store, SMS reconciler, regression run | full existing suite unchanged |
| F | Independent security review, device matrix | findings closed |
| G | Staging evidence only. **No OTA dispatch.** | your explicit authorization |

## 5. Blockers and decisions needed before Phase C

1. **Toolchain.** I cannot run Flutter here. Either you run the commands I give you and paste output, or you point me at an environment that has the SDK. Without this I can write code but cannot honestly report test counts.
2. **Git state.** Please confirm the branch to work on. I propose a new branch `feature/voice-upi-prep` created from your current branch, with no commits unless you authorize them.
3. **Speech UI choice** (native dialog vs `speech_to_text`), see 3.1.
4. **VPA source.** Confirm the "user supplies and confirms a VPA per contact, else open the UPI app" model, since no phone-to-UPI lookup exists.
