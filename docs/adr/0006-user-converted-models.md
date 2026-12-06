# ADR 0006 — Models whose license forbids our redistribution keep user-side download and on-device conversion

## Status
Accepted. Amends ADR 0003 (its invariant "shipping apps contain no converter" no longer holds
for the models listed here).

## Context
- License audit (`QuantumPublish/docs/research/model-licenses.md`, re-read 2026-12-05):
  - **MiniMax-H3-Image**: license excludes the EU, UK, Republic of Korea and USA (Art. 5);
    distribution only within the Applicable Territory. We cannot publish derivatives for a
    worldwide audience.
  - **Anima** (CircleStone NC v1.2 + NVIDIA Cosmos terms): any use "in direct interactions
    with or that has impact on third-party end users" is not a Non-Commercial Purpose (Art. 1c).
    We cannot publish derivatives for app users.
  - **Qwen-Image-2.1** (Qwen Research License): distribution of derivatives allowed for
    non-commercial purposes (§2a, §3). User decision 2026-12-05: **every suite app is and
    stays free and open source** → Qwen-Image-2.1 is published by us under ADR 0003.
- CURRENT: QIS already downloads upstream weights and converts them on device
  (`QISModelConverter.swift`).
- User decision 2026-12-05: exclude MiniMax-H3-Image and Anima from publication and **keep the
  current on-device path** for them.

## Decision drivers
- Respect each upstream license; we never redistribute what we may not.
- Keep the models available to users who are entitled to them under their own acceptance.
- One store: converted output must still obey ADR 0001/0002.

## Alternatives considered
1. **Drop both models from QIS** — simplest, loses two families users already have. Rejected by user.
2. **Publish gated derivatives anyway** — violates the territory / end-user clauses. Rejected.
3. **User-side upstream download + on-device conversion into the shared store** — Retained.

## Decision
- A model is **published** (ADR 0003) when the audit allows redistribution of quantized
  derivatives to app users; otherwise it is **user-converted**. Current user-converted set at
  decision time: `minimax-h3-image`, `anima`. The live list is `QuantumPublish/docs/models.md`.
- A user-converted model MAY use **published components** when a component is itself
  redistributable (e.g. MiniMax H3's text encoder = Qwen3-VL-32B, Apache-2.0): the converter
  consumes the published component and converts only the rest.
- User-converted flow: the user accepts the upstream license in the app (full text shown,
  territory clause highlighted for MiniMax) → the app downloads the pinned upstream revision
  to the store `tmp/` → converts to the chosen variant (q8/q6/q4, same recipes as for
  published models) → writes blobs + a manifest with `origin: "local-conversion"` into the
  shared store → **deletes the upstream originals**.
- Local-conversion manifests are never uploaded nor listed in `quantum-catalog`; the Portal
  shows them as "converted on this Mac" with their license.
- The converter code for these families lives in the owning engine (QIS) and is the same code
  used offline to produce published variants for other families.
- **Licence labelling for published non-commercial models** (Qwen-Image-2.1): in-app license
  acceptance before download, and a visible "research / evaluation only" label on the model.

Invariants:
- **No derivative of a user-converted model is ever uploaded by us.**
- **User-converted models live in the shared store like any other model; upstream originals
  never persist after a successful conversion.**
- **A model changes category only through an updated license audit row.**

## Consequences
- + MiniMax and Anima stay usable for entitled users; licenses respected.
- − QIS keeps its converter and the upstream download path (Hugging Face auth may be needed
  for gated upstream repos) — extra code and tests that ADR 0003 hoped to remove.
- − Long first-run (download bf16 + convert) and peak disk usage = original + output for
  these two families.
- − The territory restriction is enforced by the user's acceptance, not by geo-blocking.

## Validation
- QIS test: convert, store, load a user-converted model; originals absent from the store afterwards.
- Catalogue publish script refuses any model whose audit row is not "publish allowed".

## References
- `QuantumPublish/docs/research/model-licenses.md` §1, §2, §4; ADR 0001, 0002, 0003.
