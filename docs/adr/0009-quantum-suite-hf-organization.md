# ADR 0009 — Third-party quantized models are published by the `quantum-suite` Hugging Face organization

## Status
Accepted (2026-12-06). Amends ADR 0003 ("Where": the publishing account).

## Context
- ADR 0003 published every suite model, and the catalogue, from the personal account `exalandru`.
- The same account also hosts models trained or fine-tuned in-house (Quantum Quill, MLX drafters)
  and unrelated LLM quants (DarkGlimmer, Hermes 4.3, Arete, Qwen4 Uncensored, Mistral Small 4,
  GPT-OSS Coder, Muse-Glimmer). The suite's models were lost among them, and the suite had no
  identity of its own on the Hub.
- Hugging Face keeps a moved repo's full history (commit shas are unchanged) and redirects the old
  path, but a redirect breaks as soon as a repo with the old name is created again.

## Decision
- The Hugging Face organization [`quantum-suite`](https://huggingface.co/quantum-suite) (type
  Community, logo `assets/brand/quantum-suite-logo.svg`) publishes the **quantized third-party
  models used by the suite**, the catalogue `quantum-suite/quantum-catalog` and the task
  collections ("Quantum Suite · Image Generation / Upscalers / Music Generation (MLX)").
- **Models trained or fine-tuned in-house** (e.g. Quantum Quill) are published under the personal
  account `exalandru`; when an app uses one, its catalogue entry points there.
- Every reference names the new owner directly; nothing relies on Hub redirects.
- Moving repos between owners re-issues their manifests (`source.repo` changes, so the manifest
  bytes change and the model gets a new release, spec §1); the data commits and the blobs are
  unchanged, so installed models update without downloading weights. Tooling:
  QuantumPublish `quantum-publish rehome` + `tools/rehome.py`.

## Consequences
- 2026-12-06: the 15 suite models and the catalogue moved from `exalandru` to `quantum-suite`;
  manifests re-issued at release 2, catalogue sequence 8; collections recreated in the organization.
- Not moved (stay on `exalandru`): the LLM quants listed above and the superseded
  `SeedVR2-8bit-mlx` / `SeedVR2-6bit-mlx` repos.
- QuantumKit's `CatalogueClient` defaults to `quantum-suite/quantum-catalog`; QuantumPublish
  publishes to `quantum-suite` by default.
- GitHub repositories (apps, converters, `quantum-releases`) stay under `exalandru` on GitHub.
