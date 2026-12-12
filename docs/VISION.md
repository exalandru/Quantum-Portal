# Quantum Portal — Vision

Quantum Portal is the companion app of the Quantum Suite (QIS, QU, QMC, QME…): a small launcher that installs,
updates and opens the suite's apps and manages the ML models they share. (This is the original idea, kept: "a small
launcher app for installing, updating and launching the apps from the Quantum Suite".) The product description for
users is the [README](../README.md).

## Why it exists

Each app currently ships its own model directory, its own manifest format and, for some,
an on-device converter that downloads full-precision weights and quantizes them locally.
The result is tens of GB per app, slow first runs, and no way for one app to reuse what
another already downloaded.

The Portal and the shared store fix that **now**, while the suite has no real users and
the cost of changing paths and formats is minimal.

## V1 scope

- **Shared model store**: one store for the whole suite, usable with or without the Portal.
- **Pre-quantized models**: every third-party model is published by us on Hugging Face, in the
  [`quantum-suite`](https://huggingface.co/quantum-suite) organization (ADR 0009), in q8, q6 and q4;
  models we train ourselves are published under `exalandru`. Apps never download original weights and never convert locally,
  except for models whose license forbids our redistribution (ADR 0006).
- **Model management UI**: what is installed, by which app it is needed, size per app,
  download / update / remove.
- **App install & update**: install, update and launch every suite app from one place.

## Not in V1

- Mac App Store distribution (the store layout is designed so it stays possible).
- Accounts, telemetry, payments.
- Self-update of the Portal beyond the standard mechanism chosen in ADR 0005.

## Principles

- Every suite app is and stays **free and open source** (this is also what makes the
  non-commercial Qwen-Image-2.1 license usable, see ADR 0006).

- The Portal is **optional**: every app reads and writes the shared store through the same
  shared client package; the Portal is a management UI on top of it.
- No legacy: per-app model directories and per-app manifest formats are removed; on-device
  converters remain only for user-converted models (ADR 0006).

Decisions: see [docs/adr/](adr/README.md). Current state and remaining work: [STATUS.md](STATUS.md).

## Workspace layout

All suite repositories live together under `$QUANTUM_DEV_DATA/Projects/Quantum-Suite/` —
the Portal, QuantumKit, QuantumPublish, QuantumStylus and every app repository. Suite-wide
documentation stays in the Portal repository: the ADRs (`docs/adr/`), this vision, the store
format spec (`docs/specs/`) and the suite-level plans.

## Deferred decisions (recorded 2026-12-06, not yet implemented)

The suite is growing fast, and several apps grew from shared code. Consolidation is the plan;
these decisions are recorded now and executed later, one at a time.

- **App icons**: the new per-app icon set lives in this repository (Portal commit `be90b3a`:
  icon colours, redrawn Image Upscaler and Film Maker icons). Each app must integrate its icon.
- **QVU becomes Quantum Upscaler** — done 2026-12-09: QIU folded in (video *and* image upscaling, one queue),
  bundle `com.exalandru.qu`, appId `qu`, repo `QuantumUpscaler`; QIU archived.
- **QIS + QFM → Quantum Media Studio** — done 2026-12-10: merged into Quantum Image Studio (name kept), one app and
  one engine for image *and* video generation; QFM retired and archived. Bundle id and icon of QIS unchanged.
  QIS, QVU, QIU and QFM all shared substantial engine code; merging them simplifies the suite.
- **Speculative decoding (MTP) for the Stylus rewriter in the apps** — deferred 2026-12-10. The Stylus oQ8e build ships
  Google's Gemma 4 E4B MTP assistant as `language_model.mtp.*` (`model-mtp.safetensors`); the QIS/QMC rewriter loaders
  leave that shard out and decode without speculation. Measured on one seedance rewrite: Swift engine without MTP
  78 tok/s; oMLX 54 tok/s without, 74 with MTP, acceptance 35 % (the assistant was trained on stock Gemma, not on
  Stylus outputs). Worth porting only after retraining the assistant on Stylus outputs, and once real-use latency
  says a rewrite is too slow; the port needs the MTP head model, the draft/verify loop and KV rollback in Swift.
- **MAGI-2 (Sand AI) video in QIS** — deferred 2026-12-12, too heavy for now (like H3 video). Tested locally
  through a community Python MLX port: 540p 10 s with audio in 1 h 35, peak 73 GB. Only a 4-bit variant fits 96 GB;
  the native port is 2-3x the SkyReels one. Licences, memory and port lots: `.hermes/decisions/2026-12-12/1-magi2-integration.md`.
- **Under study** (no decision yet):
  - an Image/Text-to-3D-object app, in the style of Tripo;
  - a TTS / voice-cloning app in the style of Eleven Labs — worth building only if it adds
    value over what already exists;
  - **Quantum Stylus Studio**: a small app built around the Stylus model, for working on
    prompts, saving them and turning them into templates.

Each of these becomes an ADR (or a set of briefs) when its implementation starts.

## Repositories

| Repository | Owns |
|---|---|
| `Quantum Portal` (this one) | the Portal app; suite-wide ADRs (`docs/adr/`) and the store format spec (`docs/specs/`) |
| `QuantumKit` | shared Swift packages: `QuantumStore` (store client, manifest types), `QuantumUI` (design system), `QuantumModels` (in-app Models sheet, `SuiteApp`) |
| `QuantumPublish` | publication to Hugging Face: tooling, per-model recipes, the distribution registry (`docs/models.md`), the license audit (`docs/research/model-licenses.md`), publication plans |
| `QuantumStylus` | Stylus 4B, the in-house prompt rewriter: data, training, evaluation (published through QuantumPublish) |
| the apps (QIS, QU, QMC, QME, …) | each app and its engine; they read the shared store through QuantumKit |

