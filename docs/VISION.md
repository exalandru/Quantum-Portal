# Quantum Portal — Vision

Quantum Portal is the companion app of the Quantum Suite (QIS, QVU, QIU, QFM, QMC, QME…).
It installs, updates and launches the suite's apps and manages the ML models they share.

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

Decisions: see [docs/adr/](adr/README.md).

## Repositories

| Repository | Owns |
|---|---|
| `Quantum Portal` (this one) | the Portal app; suite-wide ADRs (`docs/adr/`) and the store format spec (`docs/specs/`) |
| `QuantumKit` | shared Swift packages: `QuantumStore` (store client, manifest types), `QuantumUI` |
| `QuantumPublish` | publication to Hugging Face: tooling, per-model recipes, the distribution registry (`docs/models.md`), the license audit (`docs/research/model-licenses.md`), publication plans |
| `QuantumStylus` | Stylus 4B, the in-house prompt rewriter: data, training, evaluation (published through QuantumPublish) |
| the apps (QIS, QVU, QIU, QFM, QMC, QME, …) | each app and its engine; they read the shared store through QuantumKit |

