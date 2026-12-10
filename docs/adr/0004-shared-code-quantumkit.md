# ADR 0004 — Shared code is a source-level Swift package set (QuantumKit), statically linked into each app

## Status
Accepted for the mechanism and the store client. Engine-module extraction: Proposed, ordered
by measured duplication (below), each extraction witnessed by the owning apps' goldens.

## Context

CURRENT (observed 2026-12-05):
- Every engine is a separate executable driven by its app over a line-JSON protocol
  (`src/engine/PROTOCOL.md` in QIS, QFM, QMC, QVU, QIU; QFM's says "adapted from the Quantum
  Image Studio protocol").
- All engines pin the **same** `mlx-swift 0.33.0`; QIS, QFM, QMC also pin `mlx-swift-lm 3.33.0`
  and `swift-transformers 1.4.0`.
- Engine sources (non-test LOC): QIS 29.3k, QMC 8.8k, QVU 7.4k, QIU 7.2k, QFM 3.9k.
- Measured duplication (same file name, `difflib` similarity):
  - **QIU ↔ QVU: ~20 files, ~3,000 LOC, similarity 0.97–1.00 but not identical** — QIU's
    SeedVR2 engine (DiT, VAE, tiling, colour correction, media I/O, converter, events) is a
    fork of QVU's that has started to drift.
  - QMC ↔ QIU/QVU: `VAE.swift` 0.87, `Converter.swift` 0.81, `DiT.swift` 0.71 (derived).
  - QIS ↔ QFM: `Goldens` 0.91, `Parity` 0.97, `EngineRunner` 0.57 (shared pattern, diverged).
  - QIS/QIU/QVU: `WeightStore.swift` 0.76–0.78.
- ADR 0002 requires every app to load models through one store client.

## Decision drivers
- One implementation per concern (store client, protocol host, SeedVR2…), no silent drift.
- Apps stay independently releasable; an update of one app never breaks another at runtime.
- Each app's goldens remain the proof of its engine.
- Compatible with sandbox / App Store later.

## Alternatives considered
1. **Keep copying** — status quo; the QIU/QVU fork already drifts. Rejected.
2. **Shared runtime framework / shared engine binary installed once** (e.g. by the Portal)
   — saves a few MB of disk, but couples every app to one installed version, makes the Portal
   mandatory and breaks App Store packaging (apps must be self-contained). Rejected.
3. **Source-level SwiftPM packages, statically linked into each app/engine, versioned with
   tags** — Retained.

## Decision
- A new repository **QuantumKit** holds SwiftPM library products. Apps depend on it by tag
  (local path override allowed in development only). Each app embeds its own copy; there is
  no runtime sharing of code between apps.
- Products, in this order:
  1. `QuantumStore` — the store client of ADR 0001/0002 (resolve, install, GC, catalogue).
     **Mandatory for V1; every app and the Portal use it.**
  2. `QuantumEngineHost` — app↔engine process host and line-JSON protocol framing
     (lifetime, cancel, busy rules), replacing the per-app copies.
  3. `SeedVR2MLX` — the SeedVR2 engine shared by QVU and QIU (largest measured duplication).
  4. Further model/kernel modules (VAE blocks, RoPE, golden/parity harness) only when two apps
     use them and the extraction is proven by both apps' goldens.
- The MLX dependency versions are pinned once in QuantumKit; apps take them from there.
- Model-specific engine code used by a single app stays in that app.

Invariants:
- **A concern implemented in QuantumKit has no second copy in any app.**
- **No app depends at runtime on another app or on the Portal being installed.**

## Consequences
- + Fixes once, the QIU/QVU drift stops; store behaviour identical across apps.
- − Cross-repo workflow: a QuantumKit change needs a tag and a bump in each app; CI of the
  consumers must run on the bump.
- − Common MLX version forces coordinated upgrades across the suite (already the case de facto).
- − Extraction cost: reconcile the drifted copies (decide which side is correct) with goldens.

## Validation
- After each extraction: grep shows no remaining copy; both consumer apps' engine goldens pass
  unchanged against the extracted module.
- Duplication re-measured after the SeedVR2 extraction (target: 0 near-identical files between QVU and QIU).

## Open questions
- Monorepo for the suite vs separate repos + QuantumKit: not required by this decision;
  revisit if cross-repo bumps become the bottleneck.

## References
- Measurements: this conversation, 2026-12-05 (file-name + `difflib` similarity on `src/engine/Sources`).
- ADR 0001, ADR 0002.

## Note 2026-12-10

QFM is retired: merged into Quantum Image Studio (one app for image and video, bundle `com.exalandru.qis`, name kept). Mentions of QFM above are history and were not rewritten.
