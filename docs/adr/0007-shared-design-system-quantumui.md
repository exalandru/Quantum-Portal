# ADR 0007 — Shared SwiftUI design system (`QuantumUI`) in QuantumKit

## Status
Accepted. Extends ADR 0004 (adds a product to QuantumKit).

## Context

CURRENT (measured 2026-12-05 on `src/app/Sources` of each app):
- **Every app has its own `Theme.swift`** (QIS, QVU, QIU, QFM, QMC, QME, and Fountain-Studio),
  all with the same QVU palette (`#0d1117`, `#151b24`, `#1c242f`, `#10151c`, accent `#5eb8ff`…).
- Two diverged component lineages:
  - **QIS → QFM → QMC**: `Tag`, `HeaderLabel`, `ModelDot`, `KbdBadge`, `QISButtonStyle` /
    `QFMButtonStyle` / `QMCButtonStyle` (same component renamed per app); Theme similarity 0.46–0.56.
  - **QVU → QIU (→ QME)**: `Tag`, `HeaderLabel`, `QVUButtonStyle`, `IconButton`, `TextIconButton`,
    `QVUSwitch`, `SegmentedPill`, `SelectMenu`, `Hint`, `ProgressBars`; QVU↔QIU Theme similarity 0.99
    (QIU still uses the `QVU*` names).
- Non-UI app code also duplicated: `ModelInstaller.swift` (5 copies, 315–1024 lines),
  `HFAccess.swift` (3 copies, near-identical), `EngineHost.swift` (4 copies), `Paths.swift` (5).
  These are replaced by `QuantumStore` / `QuantumEngineHost` (ADR 0004), not by this ADR.
- Each app's HTML mockups are its UI contract (`.hermes/mockups/UI-DIRECTION.md`); QME's
  contract already states "QVU palette verbatim, Theme.swift must mirror them exactly" and a
  size system (32 / 28 / 22 px).
- The Portal will need the same components (mockup `qp-main.html` uses the same tokens).

## Decision drivers
- One look across the suite; a token or component fixed once is fixed everywhere.
- Accepted per-app mockups stay the contract: unification must not regress them.
- Apps stay independently releasable (ADR 0004 mechanism: source package, statically linked).

## Alternatives considered
1. **Keep per-app themes, sync by copy** — status quo; already two lineages and renamed copies. Rejected.
2. **Tokens only (colours, spacing, fonts) shared; components stay per app** — removes the palette
   drift but keeps ~10 duplicated components per app. Rejected as the end state; it is the first
   extraction step.
3. **`QuantumUI` product: tokens + components + the suite size system** — Retained.

## Decision
- QuantumKit gains a library product **`QuantumUI`** (SwiftUI, macOS), depended on by every
  suite app and the Portal.
- Contents:
  1. **Tokens**: palette, spacing s1–s5, radii, control heights (32 / 28 / 22), fonts — one
     `Theme` mirroring a single token file `QuantumKit/Sources/QuantumUI/Resources/tokens.css` that suite mockups `@import`
     (mockups and code read the same values).
  2. **Components**: the union of both lineages under neutral names — `QButtonStyle`
     (normal / primary / ghost / danger), `QIconButton`, `QTag` (+ styles), `QHeaderLabel`,
     `QSwitch`, `QSegmented`, `QSelectMenu`, `QHint`, `QProgressBar`, `QKbdBadge`, `QModelDot`.
     Where the two lineages differ, the version matching the most recent accepted mockup wins;
     each difference is listed in the extraction report and confirmed against screenshots.
  3. **Suite surfaces**: the license acceptance sheet and model row (Portal mockup, accepted
     2026-12-05), reused by apps that download models without the Portal.
- App-specific views stay in the apps. A component enters `QuantumUI` when ≥ 2 apps use it.
- Fountain-Studio uses the same palette but is not a Quantum Suite app; whether it adopts
  `QuantumUI` is its own decision.

Invariants:
- **No suite app defines its own colour, spacing, radius or control-height constant.**
- **A component in `QuantumUI` has no copy in any app.**

## Consequences
- + Visual consistency, the Portal gets its components for free.
- − Reconciling two lineages touches every app's UI: risk of regressions vs each app's accepted
  mockups → per-app before/after screenshots at each migration.
- − Cross-repo bumps for UI tweaks (same cost as ADR 0004).

## Validation
- Grep gate per app: no `Color(hex:` and no numeric spacing/radius/height literals outside
  `QuantumUI` (allow-list for app-specific drawing code).
- Screenshot comparison of each app's accepted mockup states before/after migration; any
  difference is either a confirmed fix or a regression to undo.

## Order (with ADR 0004)
`QuantumStore` → `QuantumUI` tokens → `QuantumUI` components (QVU/QIU lineage first: closest to
QME and the Portal) → `QuantumEngineHost` → `SeedVR2MLX`.

## References
- Measurements: this conversation, 2026-12-05 (file names + `difflib` on `src/app/Sources`).
- `QuantumVideoUpscaler/src/app/Sources/QVU/Theme.swift`; `QuantumMediaEncoder/.hermes/mockups/UI-DIRECTION.md`.
- ADR 0004.

## Note 2026-12-10

QFM is retired: merged into Quantum Image Studio (one app for image and video, bundle `com.exalandru.qis`, name kept). Mentions of QFM above are history and were not rewritten.
