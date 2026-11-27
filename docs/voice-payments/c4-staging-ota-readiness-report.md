# C4 — Staging OTA Readiness and Real-Device Validation Plan (2026-11-28)

**Task:** OTA preparation and release-readiness review for the already-integrated C4 UPI Intent implementation. This was **not** an OTA publication task.

**Workspace:** `E:\Projects\Spendsense-voice-upi`. Original workspace `E:\Projects\Spendsense-dsh` was not touched.

## Final status

**BLOCKED — WORKFLOW REQUIRES PUBLICATION**

A build-only execution path exists in principle (`confirm` input other than `deploy` skips the deploy job), but it **cannot be used to build the C4 staging artifact** for three independent reasons recorded in section 5 of this addendum. No CI dispatch was made.

---

# Addendum — Authorized CI Staging Build attempt (2026-11-28)

## A1. Preflight: PASS

| Check | Expected | Actual | Result |
|---|---|---|---|
| HEAD | `d81e9be9f18467d4f597d058ab5af59ba7be2573` | identical | match |
| Working-tree entries | 46 | 46 | match |
| Fingerprint | `d503d8cf…2368d7` | identical | match |
| Staged changes | 0 | 0 | match |

Remote: `origin = https://github.com/Chaitanysai/Spendsense.git`. Local state: **detached HEAD**.

## A2. Workflow inspection (`.github/workflows/ota-publish.yml`, 24,739 bytes)

| Element | Location | Finding |
|---|---|---|
| Trigger | line 18 | `workflow_dispatch` only; inputs `confirm`, `notes`, `minimum_version` |
| Compute gate | line 51 | `if: github.ref == 'refs/heads/main' \|\| startsWith(github.ref, 'refs/heads/release/')` |
| Protected environment | line 52 | `environment: release` — where `SIGNING_KEY`/`KEY_*` live |
| Signing key decode | lines 115–131 | base64 `SIGNING_KEY` → `android/app/upload-keystore.jks`; fails closed if any secret is missing |
| Pin assertion | lines 133–169 | keystore fingerprint vs `lib/config/update_config.dart` pin via `tool/read_ota_pin.dart` |
| Build | lines 171–197 | `flutter build apk --release --dart-define=OTA_MANIFEST_URL=<OTA_BASE_URL>/manifest.json` |
| APK signature verify | lines 199–244 | `apksigner verify --print-certs`, signer digest must equal pin |
| Stage APK | lines 321–336 | copies to `ota/public/releases/spendsense-<ver>.apk`, computes sha256 |
| Generate manifest | lines 338–361 | writes `ota/public/manifest.json` in the runner workspace |
| Local manifest verify | lines 363–381 | `tool/validate_ota_manifest.dart` |
| **Artifact upload** | lines 383–393 | `upload-artifact` name `ota-payload`, path `ota/public` |
| **Deploy job** | lines 404–407 | `needs: validate`, `if: deploy_intent == 'true' && (main \|\| release/*)` → Firebase Hosting deploy |
| GitHub release creation | — | **none present** |

**Build-only path:** yes, structurally. Dispatching with `confirm=validate` sets `deploy_intent=false`, so the deploy job's `if` is false and Firebase Hosting is never written. The uploaded `ota-payload` artifact is available for download. No GitHub release is created by this workflow.

## A3. Why the build-only path still cannot produce the C4 artifact: STOP conditions

1. **The compute gate excludes this ref.** `validate` runs only on `refs/heads/main` or `refs/heads/release/*` (line 51). The C4 work is on a **detached HEAD**; a workflow dispatch would run against a ref that fails this gate, or would require creating/branching and pushing — both explicitly prohibited (no pushes, no branch changes).
2. **CI would not build the C4 code at all.** The C4 implementation is **uncommitted**: `lib/services/voice_payment/upi_intent_bridge.dart`, `lib/screens/voice_payment_screen.dart` and `android/app/src/main/kotlin/com/example/spendsense/UpiChannel.kt` are all `UNTRACKED_AT_HEAD`. Actions checkout contains only committed content, so even if the ref gate were satisfied, the artifact would be the pre-C4 app without any UPI integration. Publishing it as "the C4 staging build" would be materially false.
3. **The workflow writes the manifest unconditionally.** `Generate manifest` (lines 338–361) always writes `ota/public/manifest.json`, and `Staged APK` always writes `ota/public/releases/*.apk`, in the runner. Those files are gitignored/generated and are only *published* by the deploy job, so this alone does not publish — but it means the only supported path to the artifact is the same job that is one input value away from deploying, under `environment: release` holding the protected signing key.

Because reason 1 and reason 2 cannot be resolved without prohibited actions (commit, push, branch creation), the instruction "If the workflow necessarily publishes an OTA … STOP. Do not dispatch it. Report the exact blocker and request separate authorization" applies to the productive path, and the build-only path is non-productive. **No dispatch was executed.**

## A4. Artifact verification

Not performed — **no artifact exists**. No APK version, package identity, SHA-256, signing certificate digest, pin verification, size or CI run identifier can be recorded. None is claimed.

## A5. Prohibitions honoured

No OTA publication or activation; no GitHub release; no production manifest change; no commits, pushes or branch changes; no source modification; no device installation; no payment; no signing secret read, printed or retrieved (only *names* of referenced secrets were observed in the workflow file).

## A6. Final Git state

| Check | Result |
|---|---|
| HEAD | `d81e9be9f18467d4f597d058ab5af59ba7be2573` (unchanged) |
| Working-tree entries | 46 (unchanged) |
| Fingerprint | `d503d8cfa69ed3d84b09ef1de35058990e44a19101f76a3d809cf0207d2368d7` (preserved) |
| Staged changes | 0 |

## A7. What authorization would unblock this

The C4 artifact can only be built by CI if the C4 work is first **committed and pushed to `main` or a `release/*` branch** — a sequence that conflicts with the current freeze and requires explicit authorization for: committing the 46-entry working tree (or a scoped subset), pushing to an approved protected ref, and then dispatching `ota-publish` with `confirm=validate`. A local signed build is the alternative, but requires the release keystore, which exists only as the protected CI secret.

C4 remains **not accepted**. External independent review remains a separate governance gate.

---

## 1. Baseline verification: PASS

Checked before any action:

| Check | Expected | Actual | Result |
|---|---|---|---|
| HEAD | `d81e9be9f18467d4f597d058ab5af59ba7be2573` | `d81e9be9f18467d4f597d058ab5af59ba7be2573` | match |
| Working-tree entries | 46 | 46 | match |
| Fingerprint | `d503d8cfa69ed3d84b09ef1de35058990e44a19101f76a3d809cf0207d2368d7` | identical | match |
| Staged changes | 0 | 0 | match |

No repair, reset, clean, stash, checkout or overwrite was performed.

## 2. OTA release readiness review

| Control | Where | Assessment |
|---|---|---|
| Signed APK generation | `android/app/build.gradle.kts:15-36,56-77` | Release key from `KEY_*` env vars or `android/key.properties`. No debug-key fallback. |
| Unsigned-release fail-closed gate | `android/app/build.gradle.kts:85-107` | Throws `GradleException` when any release task enters the graph without complete credentials. **Observed firing in this task.** |
| Signing identity / certificate pin | `lib/config/update_config.dart:13-19` | Pinned SHA-256 `42c8f876…b20d367` as a code constant; not runtime-configurable. |
| Pin/keystore consistency gate | `.github/workflows/ota-publish.yml:133-169` | CI reads the keystore fingerprint and compares to the pin via `tool/read_ota_pin.dart`; fails closed on mismatch. |
| Required signing secrets | `.github/workflows/ota-publish.yml:115-131` | `SIGNING_KEY`, `KEY_ALIAS`, `KEY_PASSWORD`, `STORE_PASSWORD`; missing any → `exit 1`. |
| Monotonic version enforcement | `lib/models/update_manifest.dart:211-253,383` | Manifest requires positive `latestBuildNumber`, rejects minimum > latest, and updates only when `latest.isNewerThan(installed)`. |
| Manifest schema / URL checks | `lib/models/update_manifest.dart` | App-id, HTTPS-only, approved-host, hash and fingerprint shape validated. |
| Version/build consistency | `pubspec.yaml:4`, `build.gradle.kts:52-53` | `version: 2.0.24+49` → `versionName 2.0.24`, `versionCode 49`. Consistent. |
| APK signature verification before install | `docs/OTA_UPDATES.md:14-21`, `lib/services/update_service.dart` | SHA-256, package name and pinned signer checked before the installer is opened. |
| Download integrity / HTTPS | `update_config.dart:47-67` | Non-HTTPS manifest discarded; download hosts allowlisted. |
| Existing update channel compatibility | `update_config.dart:21`, `pubspec` | Application id `com.example.spendsense` unchanged; no OTA code modified by C4. |
| C4 regression to OTA | `git diff` | No OTA, manifest, signing, pin or version file modified by C4 work. |

No OTA security control was weakened, bypassed or replaced.

## 3. Staging artifact build

Command executed (documented OTA release invocation, `--no-pub` to avoid dependency changes):

```
E:\tools\flutter-3.47.8\flutter\bin\flutter.bat build apk --release --no-pub \
  --dart-define=OTA_MANIFEST_URL=https://spendsense-ota-2026.web.app/manifest.json
```

**Exit code: 1.** Output:

```
FAILURE: Build failed with an exception.
Release signing is not configured; refusing to build an unsigned release.
BUILD FAILED in 42s
```

Consequence: **no staging APK exists.** No unsigned APK was generated or offered as a test artifact. Verified: the only APKs under `build/app/outputs/` remain the pre-existing debug artifacts dated 11/25; no `release` output was produced. SHA-256, signature and version of a release artifact therefore cannot be recorded — none exists.

| Item | Value |
|---|---|
| Build command | as above |
| Exit code | 1 (gate) |
| APK version recorded | none (gate blocked) |
| APK SHA-256 | none |
| Signature verification | not applicable |
| Log | `C:\Users\chait\AppData\Local\Temp\opencode\c4_ota_release_gate.log` |

## 4. Staging configuration verification

- `OTA_MANIFEST_URL` is compile-time only and is supplied at build time; the URL above is the project's documented staging OTA host (`OTA_UPDATES.md`).
- The staging artifact must be built by the existing CI path (`.github/workflows/ota-publish.yml`), which injects `SIGNING_KEY` from repository secrets and asserts the pin matches before building.
- No signing credentials were invented, requested, copied or written anywhere. No production secret was modified.
- `android/key.properties` and any keystore (`.jks`) are **absent** from the workspace and absent from the environment (`KEY_ALIAS`, `KEY_PASSWORD`, `STORE_PASSWORD`, `KEY_PATH` all unset). No keystore was found anywhere under `E:\Projects`.

## 5. Blockers

1. **BLOCKER — Release signing unavailable.** The release gate requires the repository's signing secret set. Without it the build refuses by design (`build.gradle.kts:96-107`). This is a credential/authority gate, not a code defect.
2. Consequence: no staging APK, no signature verification and no version-pin evidence can be produced locally. C4-E real-device validation cannot start, because there is no installable release artifact.

## 6. OTA safety boundary — compliance

- OTA was **NOT** published or activated.
- The production update manifest was **NOT** changed (`ota/public/releases/` contains only `.gitkeep`).
- No commits, pushes, releases or branch changes.
- Source code was **NOT** modified to work around the failing gate.
- No OTA was installed on any device.
- No payment was initiated; no UPI PIN was requested or handled.

## 7. Minimal real-device validation plan (after separate authorization)

To run only after the owner authorizes both staging OTA publication and installation:

| # | Check | Pass condition |
|---|---|---|
| 1 | Installed UPI application discovery | The app lists the device's installed UPI app(s); no packaging error. |
| 2 | Payment details handed to the selected UPI app | The opened UPI app shows the same payee, amount and note the user confirmed. |
| 3 | User cancellation and safe return | Cancelling in the UPI app returns to SpendSense with a cancelled/uncertain message and no transaction. |
| 4 | Conservative returned-status handling | A reported success shows "awaiting bank confirmation"; it is never presented as verified. |
| 5 | Transaction recording stays with SMS import | No new transaction row appears from the launch; only the bank SMS later creates one. |

Constraints for that run: owner's designated test device; no unknown APKs; no device-wide setting changes; no contact/SMS deletion; READ_CONTACTS untouched outside the approved test; sanitized evidence only; no UPI IDs, phone numbers, account details or payment references in logs or reports; any actual payment needs separate explicit authorization; never request or handle the UPI PIN; no automatic retry of ambiguous payments.

## 8. Final Git-state verification

| Check | Result |
|---|---|
| HEAD | `d81e9be9f18467d4f597d058ab5af59ba7be2573` (unchanged) |
| Working-tree entries | 46 (unchanged) |
| Fingerprint | `d503d8cfa69ed3d84b09ef1de35058990e44a19101f76a3d809cf0207d2368d7` (preserved) |
| Staged changes | 0 |
| Unintended tracked-file modifications | none — the failed release build wrote only under the gitignored `build/` directory and produced no APK |

**Explicit statement: the OTA was not published, not activated, and not installed on any device.**

C4 is **not** declared accepted. External independent review remains a separate governance gate.
