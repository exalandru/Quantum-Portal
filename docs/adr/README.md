# Architecture Decision Records

| # | Title | Status |
|---|---|---|
| [0001](0001-shared-model-store-location.md) | Shared model store lives in the suite App Group container | Accepted (premise to witness) |
| [0002](0002-content-addressed-store-and-manifest.md) | Content-addressed blob store and one suite manifest format | Accepted |
| [0003](0003-prequantized-distribution-on-hf.md) | Models distributed pre-quantized (q8/q6/q4) on HF | Accepted; amended by 0006, 0009 |
| [0004](0004-shared-code-quantumkit.md) | Shared code is a source-level package set (QuantumKit) | Accepted (mechanism, store client); engine extraction Proposed |
| [0005](0005-app-install-and-update.md) | Apps installed/updated by the Portal from a public release channel | Proposed (needs Developer ID) |
| [0006](0006-user-converted-models.md) | Restricted-license models keep user-side download + on-device conversion | Accepted (amends 0003) |
| [0007](0007-shared-design-system-quantumui.md) | Shared SwiftUI design system (`QuantumUI`) in QuantumKit | Accepted (extends 0004) |
| [0008](0008-local-content-filter.md) | License-required content filtering runs locally, per model | Accepted (amended: Show anyway, dev bypass, release gate) |
| [0009](0009-quantum-suite-hf-organization.md) | Third-party quantized models published by the `quantum-suite` HF organization; in-house models on `exalandru` | Accepted (amends 0003) |
| [0010](0010-staged-model-loading.md) | Pipeline stages load one at a time; the memory peak is the largest stage; residency is an optional optimisation | Accepted (QIS/QU audit open) |

Product intent: [../VISION.md](../VISION.md). Current state and remaining work: [../STATUS.md](../STATUS.md). Store format: [../specs/model-store-format.md](../specs/model-store-format.md).

These ADRs are suite-wide (store, distribution, apps, Portal) and live here. Publication itself lives in the
**QuantumPublish** repository (`$QUANTUM_DEV_DATA/Projects/Quantum-Suite/QuantumPublish`): the per-model distribution registry
(`docs/models.md`), the license audit (`docs/research/model-licenses.md`), the publish tooling and its plans.
In-house models are developed in their own repositories (Stylus: `$QUANTUM_DEV_DATA/Projects/Quantum-Suite/QuantumStylus`).
