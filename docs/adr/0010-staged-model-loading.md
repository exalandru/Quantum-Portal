# ADR 0010 — Pipeline stages load one at a time; the peak is the largest stage

Status: Accepted (2026-12-09, user decision)
Scope: every model engine of the suite (QIS, QFM, QU, QMC, and any future app)

## Context

Generative pipelines are a chain of stages: encoders (text, image, audio), one or more denoisers
(DiT stages, refiners), decoders (video/audio VAE, vocoder), upsamplers. Adding up all their weights
overstates what a model needs and rejected candidates that would run: the video survey of
2026-12-02 dismissed MAGI-2-preview as "too big" on its total size alone.

Engines already differ:

- QMC ACE-Step loads and evicts its stages in sequence (`QuantumMusicComposer/src/engine/Sources/QMCEngine/Pipeline.swift:194`).
- QFM LTX-2.5 keeps every component resident between requests at q8/q6 (~44 GB) for warm starts, and
  falls back to load / encode / free for bf16 (`QuantumFilmMaker/src/engine/Sources/QFMEngine/Pipeline/Residency.swift`).
- QIS and QU: per-stage behaviour not audited yet (they unload whole models on switch / on request).

## Decision

1. **Staged loading is the reference mode of every pipeline.** A stage's weights load, the stage runs,
   only its outputs are kept (embeddings, latents), and its weights are released before the next stage
   loads. Encoders are unloaded before the denoiser loads; the decoder loads only after the denoiser
   is unloaded; multi-stage denoisers (stage 1 / stage 2 / refiner) are swapped the same way.
2. **A model's memory requirement is the peak of its largest stage** (stage weights + its activations
   + the kept tensors), not the sum of its components. This figure decides whether a model fits a
   machine, which quantizations are offered, and how candidates are triaged in the model watch.
3. **Residency is an optimisation on top, never a requirement.** An engine may keep several or all
   stages resident between requests when they all fit with margin, and must release them under memory
   pressure, falling back to staged loading.

## Consequences

- QFM's LTX residency stays as is (it fits with margin and already releases on pressure).
- QIS and QU engines must offer the staged path; to be audited stage by stage when each engine is next
  touched (open item, not scheduled).
- Port inventories (I0) and the model watch state fit per stage, at each offered quantization.
- Staged loading costs load time on every request when nothing is resident; that cost is reported in
  the inventory next to the peak, so the user can weigh it per model.

## Note 2026-12-10

QFM is retired: merged into Quantum Image Studio (one app for image and video, bundle `com.exalandru.qis`, name kept). Mentions of QFM above are history and were not rewritten.
