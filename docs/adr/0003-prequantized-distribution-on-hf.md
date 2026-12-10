# ADR 0003 — Models are distributed pre-quantized (q8, q6, q4) from Hugging Face

## Status
Accepted for distribution model and variants. Amended by ADR 0006 (models whose license
forbids our redistribution are converted on the user's Mac) and ADR 0009 (published from the
`quantum-suite` organization, no longer from the personal account `exalandru`). Access mode per repo follows
the license audit (`QuantumPublish/docs/research/model-licenses.md`).

## Context

CURRENT (observed 2026-12-05):
- QIS and QFM ship an on-device converter (`QISModelConverter.swift`,
  `QFMEngine/Convert/ModelConverter.swift`): the user downloads upstream full-precision weights
  and the app quantizes them locally (QIS dev store: 106 GB; QFM: 77 GB for q8 + q6).
- QVU already publishes converted SeedVR2 weights (`tools/publish-seedvr2-weights.sh`,
  model card generator, Apache-2.0 LICENSE + NOTICE shipped).
- Upstream licenses differ per model (Apache-2.0, Gemma terms, LTX license, others unknown).

User decisions (2026-12-05): publish **q8, q6 and q4 systematically**; **no original weights**
are ever downloaded by an app; no local conversion.

## Decision drivers
- First-run friction: download size and no conversion step.
- Disk usage: user chooses the precision that fits the machine.
- Reproducibility: every user runs the exact bytes we tested.
- License compliance per model.
- Less code shipped in apps.

## Alternatives considered
1. **Keep on-device conversion as fallback** — doubles the code paths and the bugs; users
   still download bf16. Rejected (no legacy).
2. **Publish q8 only** — simplest, excludes 16–32 GB machines for the large models. Rejected
   by user decision.
3. **Self-host (own CDN / GitHub releases)** — bandwidth cost, no dedup, file-size limits.
   Rejected; Hugging Face is the transport.

## Decision

### What is published
- For every model: `q8`, `q6`, `q4` variants. The variant names the precision of the main
  weights (transformer/DiT). Components whose quality collapses at low bit-width (VAEs,
  audio VAE, latent upscalers, sensitive layers) keep the precision fixed by the model's
  **quantization recipe**, identical across variants so they are shared (ADR 0002).
- Text encoders: the recipe chooses their precision per variant; it may stay at q8 for all
  variants when q4 measurably degrades prompt adherence. The recipe is versioned in the
  manifest.
- No upstream original (bf16/fp16 full checkpoint) is published or downloaded, except
  small components kept at bf16 by the recipe.

### Where
- One HF model repo per model: `quantum-suite/<Model>-Quantum-MLX` (ADR 0009) (naming adjusted per license
  constraints, e.g. a required upstream prefix). Layout:
  `common/` (components shared by all variants), `q8/`, `q6/`, `q4/`, one
  `quantum-model.json` per variant (ADR 0002), `LICENSE`, `NOTICE`, model card.
- One catalogue repo `quantum-suite/quantum-catalog` listing, for each model, its variants,
  latest release and manifest path + sha256. Apps and the Portal read the catalogue; apps
  declare the model-id + minimum release they need.
- Access mode per repo: public with in-app license acceptance by default; **gated only when
  the upstream license requires it** (gating forces users to hold an HF account and token,
  which defeats the friction goal). Final per-model mode comes from the license audit.

### How it is produced
- Converters leave the apps. Each engine repo keeps its converter as an **offline publishing
  tool** (the engine owns its format); a shared publish script (precedent:
  QVU `publish-seedvr2-weights.sh`) converts, writes the manifest, uploads, then updates
  the catalogue.
- A variant is published only after the app's golden tests pass on it.

Invariants:
- **Shipping apps contain no converter and never fetch upstream original weights.**
- **Every published variant has a manifest, a LICENSE/NOTICE matching its upstream terms,
  and passed the app's goldens before catalogue publication.**
- **No model is published until its license row in the audit says redistribution of
  quantized derivatives is allowed.**

## Consequences
- + Smaller downloads, no conversion wait, identical bytes for every user.
- + Removes the converter code from QIS and QFM apps.
- − Publication pipeline becomes our responsibility: 3 variants × each model × each release,
  goldens per variant (q4 goldens need their own tolerances).
- − HF storage for large models × 3 variants (Xet dedup on HF mitigates shared files).
- − Dependence on HF availability; acceptable for V1.
- − A model whose license forbids redistribution cannot be in the suite as-is (to decide case
  by case: drop it, or keep a user-side download of the upstream with on-device conversion —
  which would contradict this ADR and require a superseding one).

## Validation
- License audit complete with a citation per model before the first upload.
- q4 quality: per-model goldens; if q4 is unusable for a model, that model's recipe changes
  (e.g. q4 DiT + q8 text encoder) rather than skipping the variant silently.

## Open questions
- Catalogue authenticity: HTTPS from HF + sha256 in manifests for V1; manifest signing later?
- Repo naming constraints per license (from the audit).

## References
- ADR 0002; `QuantumPublish/docs/research/model-licenses.md` (in progress);
  `QuantumVideoUpscaler/tools/publish-seedvr2-weights.sh`, `seedvr2_model_card.py`.

## Note 2026-12-10

QFM is retired: merged into Quantum Image Studio (one app for image and video, bundle `com.exalandru.qis`, name kept). Mentions of QFM above are history and were not rewritten.
