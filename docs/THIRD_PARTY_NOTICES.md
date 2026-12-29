# Third-Party Notices — SpendSense

This file documents third-party open-source components, visual assets, and typefaces used or adapted by SpendSense.

---

## 1. UI Stacks Component Adaptations (UI-006)

The following native Flutter/Dart widgets are adapted from free-tier React components published by **UI Stacks** (`https://uistacks.dev`), licensed under the **MIT License** per `https://uistacks.dev/license` (verified 2026-12-29):

- **SS-COMP-001 — `AppRollingNumber`** (`lib/widgets/app_rolling_number.dart`)
  - Reference: `https://uistacks.dev/r/rolling-number`
  - Docs: `https://uistacks.dev/components/rolling-number`
- **SS-COMP-002 — `AppExpandingSearch`** (`lib/widgets/app_expanding_search.dart`)
  - Reference: `https://uistacks.dev/r/expanding-search`
  - Docs: `https://uistacks.dev/components/expanding-search`
- **SS-COMP-003 — `AppDonutChart`** (`lib/widgets/app_donut_chart.dart`)
  - Reference: `https://uistacks.dev/r/donut-chart`
  - Docs: `https://uistacks.dev/components/donut-chart`
- **SS-COMP-004 — `AppCompareBars`** (`lib/widgets/app_compare_bars.dart`)
  - Reference: `https://uistacks.dev/r/compare-bars`
  - Docs: `https://uistacks.dev/components/compare-bars`

No React, Motion, Tailwind, shadcn, or lucide-react dependencies were added to SpendSense. All production code is native Flutter/Dart (reusing `fl_chart` for `AppDonutChart` and locally bundled SVGs for icons).

```text
MIT License

Copyright (c) 2026 UI Stacks / Meya Lab Studio

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, and distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

---

## 2. Elastic Switch Behavioral Reference (UI-006)

- **SS-COMP-005 — `AppSquishSwitch`** (`lib/widgets/app_squish_switch.dart`)
  - Behavioral reference reviewed: React Bits `SquishSwitch` (`https://www.reactbits.dev/micro/squish-switch`, upstream repository `DavidHDev/react-bits`, commit `2d616b2e0428225537d51d1ddaae00fa7f50b050`).
  - Upstream license: **MIT + Commons Clause License Condition v1.0**, `Copyright (c) 2026 David Haz` (prohibits selling, sublicensing, or redistributing the components themselves — alone, in a bundle, or as a ported version).
  - **SpendSense implementation decision:** Per owner authorization, `AppSquishSwitch` is an **independent Flutter-native implementation** built from scratch using Flutter SDK `AnimationController`, `SpringSimulation`, `GestureDetector`, and Material semantics. No React Bits JavaScript, CSS, or implementation source code was copied or translated into SpendSense. `AppSquishSwitch` is part of the SpendSense application and is not redistributed as a standalone component library.

---

## 3. Bundled SVG Icon Family (UI-001 – UI-003)

- 77 solid 20×20 SVGs from freesvgicons.org Collection #470 (Steve Schoger, MIT).
- Full provenance, per-icon IDs, hashes, and license text live in `assets/icons/svg/CREDITS.md` and `assets/icons/svg/LICENSE`.

---

## 4. Bundled Typefaces

- Inter, Outfit, Poppins, Space Grotesk, DotGothic16, Geist, Geist Mono — all SIL Open Font License 1.1; see `assets/fonts/licenses/`.
