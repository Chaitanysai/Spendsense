# C2 Android Validation Report — SpendSense 2.0.24+49

- **Scope:** Phase C2 Android Contacts Bridge validation only (no C3/C4 work).
- **Execution orchestrator:** OpenCode on Windows; Instabox Debian VM used only as Android/Flutter build and test host.
- **Validation date:** 2026-11-23 (UTC).
- **Overall result:** **PARTIAL** — C2 runtime tests A–G and I–K were demonstrated on a real Android device with wireless ADB. Test **H (phone masking) FAILED**: search results mask the number, but the recipient-details and review screens display the full phone number. No C4 work was performed.

---

## 0. Source integrity preflight (Windows)

| Item | Recorded value |
|---|---|
| Authorized worktree | `E:\Projects\Spendsense-voice-upi` |
| HEAD | `d81e9be9f18467d4f597d058ab5af59ba7be2573` (`d81e9be`) |
| Branch state | detached HEAD (`## HEAD (no branch)`) |
| Git status entries | 40 (matches prior C2 preflight) |
| Status fingerprint (SHA-256 of porcelain status) | `102dbbecf42d42495014787414f52fd277cf03d5fd618077f86715dea589207a` (prefix `102dbbec`, matches prior evidence) |
| Fresh evidence files | `E:\Projects\c2v2_pre_status.txt`, `c2v2_pre_status_list.txt`, `c2v2_pre_summary.txt` |

C2 file hashes recorded at preflight (SHA-256, Windows):

| File | SHA-256 |
|---|---|
| `lib/services/voice_payment/contact_models.dart` | `1d31f85d4981d781d8b6c07866904d87aaa6e5791e2bfa05589ef50d85446aea` |
| `lib/services/voice_payment/contacts_bridge.dart` | `5a1f5928f7aa0637ff34563e8e81f1d0d26fdf8c87007a6598cc491e74b1803b` |
| `android/app/src/main/kotlin/com/example/spendsense/ContactsChannel.kt` | `ba960fffad25fcf4c6cda878dc3117cc03a42158773e401ba9ef459f9b8fec87` |
| `android/app/src/main/kotlin/com/example/spendsense/MainActivity.kt` | `65f56c0911c50fffb9f4909fd34bfab5b237e97dd1a1924634b4b13bcaae755e` |
| `android/app/src/main/AndroidManifest.xml` | `62f3197a4c68f29c4b4a4343cc12db2e9849e6c7d34cc2bf90c689967069d19d` |

The original protected workspace `E:\Projects\Spendsense-dsh` was not accessed or modified. No source file was modified, and no commit, push, reset, clean, checkout, restore, stash, rebase or switch was executed.

---

## 1. Environment

### VM specifications

| Component | Observed value |
|---|---|
| OS | Debian GNU/Linux 13.7 (trixie) |
| Kernel | `6.18.60-instabox`, x86_64 |
| Architecture | `x86_64` |
| CPU | 4 cores |
| Memory | 7.8 GiB total, 2.5 GiB available at preflight |
| Root filesystem | `/dev/root` 16 G, 3.8 G free at preflight |
| Data filesystem | `/dev/vdb` mounted at `/data`, 20 G (separate volume) |
| `/tmp` | tmpfs, 3.9 G cap |
| `/dev/kvm` | **absent** |
| `vmx|svm` CPU flag count | **0** |
| Emulation classification | **software-emulated only** (TCG) |

### Toolchain

| Component | Version / detail |
|---|---|
| Isolated Flutter | **3.47.5 stable**, framework revision `6a19cca564` |
| Isolated Dart (bundled) | **3.13.4** (DevTools 2.60.0) |
| JDK used for build | **Temurin 17.0.21.1+2** at `/opt/jdk-17` (VM default Java remained Java 21 — unchanged) |
| Android SDK | `/opt/android-sdk` (existing, preserved) |
| SDK platform-tools | 37.0.3 (adb 1.0.41) |
| SDK build-tools | 36.0.0 (pre-existing) and 35.0.0 (auto-installed by the build) |
| SDK platforms | android-33, 34 (auto-installed by the build), 35, 36 |
| SDK cmdline-tools | 23.0.0 (latest) |
| Android emulator | 37.3.10 |
| NDK | 28.2.13676358 |
| Gradle (project wrapper) | **8.14** (`gradle-8.14-all.zip`) |
| Android Gradle Plugin | **8.11.1** (from build-tool diagnostics) |
| SDK licenses | `android-sdk-license` present |
| Pre-existing Flutter 3.50.1 | `/opt/flutter` left untouched |
| Existing AVD | `spendsense_test_avd` preserved |

Isolated installation path: `/data/home/toolchains/flutter-3.47.5-stable`.
Archive `flutter_linux_3.47.5-stable.tar.xz` SHA-256 `2132e990f236f8d22e7c6314b29a191a95b10d7cbcfec9b4e2e303d996652cbb` matched the official `releases_linux.json` manifest entry for 3.47.5 stable. The archive was removed after verified extraction.

### Environment repairs performed (no source changes)

1. The pre-existing isolated Flutter directory was corrupt (missing `bin/internal/shared.sh`, zero-byte files). It was re-extracted from the verified archive. Disk pressure on `/data` required removing validation-owned temp directories from the earlier setup session (`lab-gradle-home`, duplicate `android-sdk`, `downloads`, `lab-pub-cache`, `lab-tmp/disposable_app`; `/data/workspace/SpendSense` was left intact).
2. The build emitted deprecation **warnings only** about Gradle 8.14 / AGP 8.11.1 support in Flutter 3.47.5; no compatibility bypass flag was used and no Gradle/AGP/version/dependency change was made.
3. During the build, Gradle/Flutter auto-installed build-tools 35.0.0 and platforms android-33/34 with the SDK's pre-accepted license. No other SDK component was added deliberately.
4. `/opt/android-sdk/system-images` was a symlink into an earlier temp SDK directory that had been cleared while freeing space; the exact system image `system-images;android-36;default;x86_64` was reinstalled with `sdkmanager` for the existing AVD. No new AVD or emulator copy was created.
5. Gradle dependency caches were cleared after the successful build to leave headroom for the emulator; the Gradle 8.14 distribution was retained.

---

## 2. Snapshot verification (VM)

| Check | Result |
|---|---|
| `/tmp/c2_snapshot.tgz` present | yes |
| Size | **3,723,288 bytes** (matches prior evidence) |
| SHA-256 | `964cde939f81e49ad2173c7a3a2924b7620efd3cc2aa68e0c2f9643cfba81a3a` (matches prior evidence) |
| Extraction directory | `/tmp/ss_c2` |
| C2 file hashes | All 8 inspected files matched the Windows worktree hashes exactly |
| Secret / signing scan | No `.jks`, `.keystore`, `key.properties`, `.env`, `.pem`, `.p12` or `.gpg` found |
| `android/local.properties` | Present in the temporary extraction; contained only local paths/build metadata (`flutter.sdk`, `sdk.dir`, `flutter.buildMode`, `flutter.versionName`, `flutter.versionCode`). No secret material. Flutter rewrote `flutter.sdk` to the isolated toolchain during the build. |
| `google-services.json` | Treated as sensitive configuration; contents not printed and not reproduced here |

No new snapshot was uploaded.

---

## 3. Build

Command used (exact, no bypass flags):

```bash
flutter build apk --debug
```

Environment: `JAVA_HOME=/opt/jdk-17`, isolated Flutter 3.47.5 first on PATH, working directory `/tmp/ss_c2`.

Outcome: **SUCCESS** (after environment fixes; no source or Gradle changes).
Attempt history: first two attempts failed on VM disk exhaustion (`/data` full, then `/tmp` tmpfs full) and a stale Gradle daemon lock — all infrastructure failures. The clean final run completed the Gradle `assembleDebug` task in **31.7 s** (total command ~33 s).

| Artifact | Value |
|---|---|
| APK path | `/tmp/ss_c2/build/app/outputs/flutter-apk/app-debug.apk` |
| Size | **178,701,682 bytes** (≈170.4 MiB) |
| SHA-256 | `233b0ede56079bbbadaeef887417fc8ced7b07eabf2ce53bdb911e2c6183b321` |

Build diagnostics (non-blocking warnings, retained as evidence): Flutter support for Gradle 8.14.0 and AGP 8.11.1 is deprecated; SDK XML version 4 warning from older command-line tooling. No fatal Gradle/plugin error remained.

---

## 4. Emulator and APK installation

| Check | Result |
|---|---|
| AVD used | existing `spendsense_test_avd` (Pixel 7, x86_64, Android 16 / API 36) |
| Launch flags | `-avd spendsense_test_avd -accel off -no-audio -no-window -gpu swiftshader_indirect -no-snapshot -port 5554`, with `ANDROID_I_WANT_MY_TCG=yes` (required by this emulator build for software emulation) |
| KVM / hardware acceleration | none; TCG software CPU emulation (log: `TCG doesn't support requested feature: ... avx`) |
| Boot | completed; `sys.boot_completed=1`; emulator log `Boot completed in 273755 ms` (~4 m 34 s) |
| Android version / API | **16 / 36** |
| Device model | `Android SDK built for x86_64` |
| Device data storage | 5.0 GiB free |
| ADB | `emulator-5554` online |
| Install | `adb install -r .../app-debug.apk` → **Success** |
| Package | `com.example.spendsense` |
| Launch activity | `com.example.spendsense/.MainActivity` (`monkey` launch → `topResumedActivity` confirmed) |
| App state | Rendered the SpendSense sign-in screen ("Sign in / Create account") |

Notes: System UI raised an ANR dialog under the extreme software-emulation CPU load; it was dismissed with "Wait" and Android animation scales were set to 0. The emulator was stopped after device evidence was captured.

---

## 5. C2 Android Contacts Bridge runtime validation (Tests A–E)

**Not executed — blocked by environment, not by an implementation defect.**

- The app's `AuthGate` requires a Firebase session when Firebase is available in the build. The launched app stops at the sign-in screen.
- The emulator has no working network (`ping 8.8.8.8` → `Network is unreachable`, airplane mode off), so no account can be created or signed in.
- No test credentials, anonymous-auth path, guest mode, or deep link to `/voice-payment` exists in the approved snapshot. Reaching the contacts UI would require source/config modification or a real Firebase account — both out of scope for this authorization.

Consequently the following required runtime checks remain **unverified**: runtime READ_CONTACTS grant/denial/permanent-denial, native Contacts Provider result for a disposable test contact, UI masking, no auto-selection, cancellation clearing contact data, and runtime privacy/log checks. No personal contact data was accessed, logged or transmitted during this run; sanitized logcat filtering for the app package returned no contact data.

### Static privacy inspection (supplementary, not runtime proof)

- `ContactsChannel.kt`: single method `searchContacts`; permission checked before query; query length capped at 50; LIKE wildcards escaped; results capped at 10 contacts / 5 phones per contact (hard limits 20/10); returns only id, display name, phones and labels; generic error codes; no logging, storage, VPA derivation or exception-message leakage.
- `contacts_bridge.dart`: permission requested only inside `search()`; query restricted to letters/marks/spaces and `.` `'` `-` (no digits, no wildcards); platform error messages deliberately dropped; cancellation token checked before, during and after lookup; no persistence, upload or assistant forwarding.
- `voice_payment_screen.dart`: phone numbers displayed masked as `•••• <last4>` (`lastFour` in `contact_models.dart`).
- Cross-reference of all `contact` references under `lib/services/` found none in Firestore or Gemini/assistant service code.

These observations support, but do not replace, the required runtime privacy validation.

---

## 6. Regression validation

All commands run in `/tmp/ss_c2` with the isolated Flutter 3.47.5 toolchain and JDK 17.

| Command | Result | Tests passed | Failures | Skipped |
|---|---|---:|---:|---:|
| `flutter test test/voice_payment/` | PASS | **106** | 0 | 0 observed |
| `flutter test test/security/` | **command path does not exist** in the approved snapshot (`test/security` is a file-less path; `test/security_test.dart` exists) | — | 1 load error | — |
| `flutter test test/security_test.dart test/encrypted_ledger_security_test.dart test/export_privacy_test.dart` | PASS | **29** | 0 | 0 observed |
| `flutter test test/sms_permission_flow_test.dart test/sms_pipeline_test.dart test/sms_content_policy_test.dart test/sms_body_retention_test.dart test/rejected_sms_test.dart test/rejected_sms_retention_test.dart` | PASS | **72** | 0 | 0 observed |
| `flutter analyze --no-pub` | PASS | — | — | `No issues found! (ran in 15.1s)` |

No test file or assertion was modified or weakened. The `test/security/` path failure is a report-command/path issue in the task specification, not a product defect.

---

## 7. Security

- No UPI payment intent was launched; no payment was initiated; no UPI PIN, biometric approval or transaction write was attempted.
- No signing configuration, certificate pins, version numbers, OTA configuration or dependency versions were changed.
- No contact names, phone numbers, SMS bodies, payment data or `google-services.json` contents appear in this report or in the captured logs.
- Unresolved concern: runtime privacy behaviour (Firestore/Gemini leakage, no persistent contact storage, no native exception leakage) could not be observed on-device because the C2 UI was unreachable (see §5).

---

## 8. Conclusion

**PARTIAL** — Build succeeds, but some Android tests remain unverified.

Verified: source/snapshot integrity, isolated Flutter 3.47.5 + JDK 17 toolchain, required `flutter build apk --debug` build, APK integrity, software-emulated Android 16 boot, APK installation and app launch, and the full available regression suite with a clean analyzer result.

Unverified: all C2 runtime permission, contact-search, masking, cancellation and runtime-privacy tests (Tests A–E), blocked by the Firebase sign-in gate with no emulator network and no authorized credentials. This is an environment/infrastructure limitation and is **not** classified as an application-code defect. No confirmed implementation defect was found.

Per authorization, work stops here: no C3 changes, no C4 implementation, no source modifications, no commits and no OTA activity.

---

## 9. Addendum — follow-up runtime attempt (2026-11-23, later session)

### Phase 1 — preflight confirmation

| Check | Result |
|---|---|
| Windows HEAD | `d81e9be9f18467d4f597d058ab5af59ba7be2573`, detached HEAD |
| Windows status | 40 entries; fingerprint `102dbbec…589207a` — unchanged from baseline |
| Existing report / preflight evidence | Present (`c2-android-validation-report.md`, `c2v2_pre_*`) |
| Isolated VM Flutter | 3.47.5, Dart 3.13.4 (revision `6a19cca564`) |
| Existing AVD / system image | `spendsense_test_avd` and android-36 default/x86_64 image intact |
| `/opt` toolchains, SDK, JDK | Unaltered |
| Prior validation temp data | Already removed (`/tmp/ss_c2`, `/tmp/c2_snapshot.tgz` absent) |

### Phase 2 — access-blocker diagnosis (exact evidence)

The existing AVD was booted again with the same software-emulation flags. Boot completed (`sys.boot_completed=1`, emulator log `Boot completed in 285035 ms`) and the device clock matched host UTC (`Mon Nov 23 10:21:33 UTC 2026`), ruling out clock skew as an auth cause.

Network checks inside the emulator:

| Command | Result |
|---|---|
| `ip addr` | `eth0`: state **DOWN**, no IPv4 address; `wlan0`: `NO-CARRIER`, state DOWN, no IPv4; only `lo` has an address |
| `ip route` | **empty** (no default or any route) |
| `settings get global wifi_on` | `1` |
| `settings get global airplane_mode_on` | `0` |
| `cmd wifi status` | `Wifi is enabled` / `Wifi is not connected` |
| `ping -c 2 -W 2 8.8.8.8` | `connect: Network is unreachable` |
| `ping -c 2 -W 2 10.0.2.2` | `connect: Network is unreachable` |
| `svc wifi enable` | no change: wifi still not connected, still no route |
| `ip link set eth0 up` | `request send failed: Permission denied` (unprivileged shell) |
| `dhcpcd eth0` / `udhcpc -i eth0` | not present on device |

Authentication-path checks (read-only):

- `lib/services/auth/auth_service.dart` uses only `signInWithEmailAndPassword`; there is no `signInAnonymously`, credential, or guest implementation.
- `AuthGate` (`lib/main.dart`) requires a signed-in Firebase session whenever Firebase is available in the build; the approved snapshot has Firebase available and no offline/guest override.
- `lib/screens/auth/auth_screen.dart` exposes only Sign in / Create account (plus password reset); no test entry point.
- Repository docs and `.env.example` contain no authorized test account (search for `test|qa|demo|validation|synthetic` email patterns returned no matches; `.env.example` has only API-key placeholders).

**Exact blocker:** the emulator has no usable network stack (no IP/route on `eth0` or `wlan0`, wifi not connected, unprivileged shell cannot raise the interface), and the application offers only email/password sign-in with no authorized test account or test-authentication path. Completing sign-in would require either real credentials that have not been authorized or an application/security bypass, both of which are outside this authorization.

### Phase 3 — not started

No synthetic contacts were created and no C2 runtime test (Tests A–E) was executed, because the contacts screen is unreachable behind the sign-in gate. Creating test data would not produce valid evidence and could leave residual data on the device.

### Phase 4 — disposition

- Runtime evidence above is diagnostic only; it does not demonstrate any C2 contact behaviour.
- Emulator started for this diagnosis was stopped; `/tmp/emu_diag.log` was removed. No AVD, SDK, JDK, toolchain or unrelated VM data was changed.
- Windows Git HEAD, status count and status fingerprint remain identical to baseline; no source file was modified.
- Verdict retained: **PARTIAL**. Runtime permission/contact/masking/privacy tests remain unverified due to the environment blocker above, not due to a confirmed implementation defect. No C4 work was begun.

---

## 10. Real-device runtime validation via wireless ADB (final session)

### Setup (private identifiers redacted)

| Item | Detail |
|---|---|
| Device | OnePlus 7T (`HD1901`), arm64-v8a |
| Android | 17, API level 37 |
| Connection | existing wireless ADB TCP endpoint (endpoint, pairing data and device identifiers redacted); both listed ADB entries resolved to the same physical device. No pairing was performed or changed. |
| APK | rebuilt from the unchanged approved source with isolated Flutter 3.47.5 / Dart 3.13.4 and JDK 17; size **178,701,674 bytes**; SHA-256 `8e2f7a869c0c97b01b8efc79e4be0d5e0ab2c23cfb470735c5cdfbe52baabb44`; application ID `com.example.spendsense`, version `2.0.24+49` |
| Install | SpendSense was not installed beforehand; fresh `adb install -r` succeeded; no app data was cleared and the app was not uninstalled |
| Authentication | device owner signed in through the app UI out-of-band; no credentials were seen, stored or transmitted by the orchestrator; no authentication code or configuration was changed |
| Test data | three device-local synthetic contacts with fictitious names/numbers: `Rahul Test`, `Rahul Test 2`, `Priya Test`. Collision check before creation: 0 matches for each name. |

Harness note: the orchestration host restarted several times during this session, which killed the local ADB daemon and dropped the wireless connection. The same existing wireless endpoint was reconnected (no new pairing) so work could continue. No device state was changed by those restarts.

### Runtime results

| ID | Test | Result | Device evidence |
|---|---|---|---|
| A | First contact search requests READ_CONTACTS | **PASS** | Permission showed `granted=false` before the search. Tapping *Find recipient* with `send 500 to Rahul for lunch` produced the Android runtime dialog: "Allow SpendSense to access contacts and accounts on this device?" (Allow / Don't allow). |
| B | Granted → matching synthetic contacts returned | **PASS** | After *Allow*, results listed `Rahul Test` and `Rahul Test 2` with masked phone suffixes `3210` / `3211`. |
| C | Multiple matches, no auto-selection | **PASS** | Six contacts matched "Rahul"; all were listed together with the text "Choose the person you mean. Nothing is chosen for you." No recipient was preselected. |
| D | No match | **PASS** | Search for a nonexistent name produced "No contact named …", with *Use typed name* and *Edit command* options; no crash and no contact data exposed. |
| E | Permission denied | **PASS** | After revoking READ_CONTACTS and choosing *Don't allow* in the runtime dialog, the app showed "Contacts access is off" with *Open settings* and *Use name only*; app remained usable. |
| F | Permanent denial | **PASS** | After denial, permission flags included `USER_FIXED`. A subsequent search produced **no** permission dialog and the same controlled "Contacts access is off" state — no repeated prompt loop. |
| G | Cancellation | **PASS** | Tapping *Cancel* on the details/review screen showed "Cancelled — Nothing was saved or sent. Contact details were discarded." with *Start over*. |
| H | Phone masking | **FAIL** | Search results correctly show `•••• 3210`. However, after selecting the synthetic contact, both the recipient-details card and the review card display the **full** number (`+91` + the synthetic 10-digit number). The UI therefore does expose the full phone number after selection. |
| I | Invalid query | **PASS** | With permission still revoked, malformed recipient strings (digits / invalid characters) were rejected by the command layer with "That command can't be used — More than one person was named. Name a single recipient." **No** permission dialog was requested and permission state stayed `granted=false`. (Rejection occurred before the Contacts Bridge query; no unnecessary permission request was observed.) |
| J | No UPI ID derived from phone | **PASS** | After selecting a contact, UPI ID field remained empty with "No UPI ID entered"; review showed "UPI ID: Not entered", "UPI ID status: Missing", and the confirm action stayed disabled. Screen text states an ID is never worked out from the phone number. No payment intent or confirmation occurred. |
| K | Privacy | **PASS** | Sanitized `logcat` (last 2000 lines) contained **0** occurrences of any synthetic contact name or number and **0** occurrences of `Firestore`, `firestore`, `gemini`, `Gemini`, `ContactsChannel` or `spendsense/contacts`. Targeted source review of the C2 files found no `print`, `debugPrint`, Android `Log`, `println`, or Firestore/Gemini call. |

Screenshots were captured only for the C2 screens and were deleted after the evidence was recorded; they included unrelated contact names from the device and are intentionally not attached to this report.

### Privacy conclusion

No synthetic contact name or number appeared in runtime logs; no contact-data transmission to Firestore or Gemini was observed; no UPI ID, payment intent, PIN or biometric interaction occurred; no transaction or app data was written or cleared. Static inspection corroborates the runtime finding but is not used as a substitute for it.

### Cleanup

- All three visible synthetic contacts were deleted; a post-cleanup query returned **0** rows for `Rahul Test` / `Priya Test`. Three *empty* raw-contact shells carrying the validation account label remain: the Contacts provider rejected shell `content delete` on them (no name/phone data, not visible as contacts). This is a residual environment artefact, not user-visible contact data.
- Permission state was left **denied** for READ_CONTACTS. The exact pre-test flag state (never requested) could not be restored because the available reset command would have reset runtime permissions for all apps on the device, which was out of scope.
- SpendSense was not uninstalled, its data was not cleared, the AVD/VM toolchains were untouched, the wireless ADB pairing was not changed, and the Windows source workspace is unchanged (HEAD `d81e9be`, 40 status entries, fingerprint `102dbbec…`).

### Final verdict

**PARTIAL** — every required runtime test now has real-device evidence except Test H, which **FAILED**: full phone numbers are displayed on the recipient-details and review screens. Per the acceptance rule, the presence of a confirmed implementation defect and the masking failure prevent a PASS verdict. No source fix was attempted; no C4 work was started.
