# Model distribution registry

One row per suite model: how it reaches the user. Changes only through the license audit
(`docs/research/model-licenses.md`) or a recorded user decision. ADRs 0003 and 0006 define the
categories; this file is the current list.

Other click-through models: public repo + LICENSE/NOTICE + explicit license block at the top of the model card + in-app acceptance (user decision 2026-12-05).

Distribution: **published** = q8/q6/q4 by the `quantum-suite` HF organization (ADR 0003, 0009) · **user-converted** = upstream
download + on-device conversion (ADR 0006) · **upstream** = downloaded as is from its publisher.

| Model | App | Distribution | Acceptance | Content filter | Notes / decision |
|---|---|---|---|---|---|
| Krea 2 Turbo | QIS | published | click-through | **required** (§4.2) | repo/model name must start with "Krea" |
| Qwen-Image 2.1 | QIS | published | click-through | — | label "Research / evaluation only"; "Qwen" not the primary name |
| FLUX.3 klein | QIS | published (**gated HF repo**, auto-approve) | click-through (rights granted by BFL) + HF gate | **required** (§2.e) | under the < $5M Qualifying User clause — user decision 2026-12-05, residual risk accepted; Portal signs in to HF for this model (user decision 2026-12-05) |
| Ideogram 4 | QIS | published | click-through | must not circumvent provided filters/watermarks | non-commercial, suite stays revenue-free |
| Fibo 2.0 dev + edit turbo | QIS | published | click-through | — | CC BY-NC 4.0; Bria terms beyond the deed not read |
| MOSS-Image SFT | QIS | published | none | — | Apache-2.0 |
| MiniMax H3-Image | QIS | user-converted | click-through (territory) | — | **text encoder published separately** (= Qwen3-VL-32B, Apache-2.0) — user decision 2026-12-05 |
| Anima (+ Anima-Base companion) | QIS | user-converted | click-through | — | CircleStone NC |
| Gemma 4 E4B (rewriter) | QIS, QMC | published | none | — | Apache-2.0 |
| Real-ESRGAN x4plus / anime / general-x4v3 (Hone) | QIS, QVU | published | none | — | BSD-3-Clause |
| LTX-2.5 (+ Diffusers configs) | QFM | published (**gated HF repo**, auto-approve) | click-through + HF gate | — | LTX-2 Community, < $10M (§3.5 transfer ban); Portal signs in to HF for this model (user decision 2026-12-05) |
| MiniMax H3 (video) | QFM | user-converted | click-through (territory) | — | text encoder shared with the QIS row above |
| Wan 2.2 / 2.1 VAE, UMT5 / lightx2v distill | QFM | published | none | — | Apache-2.0 |
| SkyReels V3 R2V | QFM | published | click-through | — | "Skywork" mention required — user decision 2026-12-05 |
| SeedVR2 3B / 7B / 7B sharp | QVU, QIU | published | none | — | Apache-2.0; "sharp" provenance to document |
| VOSR 2.0 (+ DINOv2, Qwen-Image VAE 2d) | QIU | published | none | — | Apache-2.0 per component; SD2.1 folder excluded |
| DRCT-L 4× Nomos2 | QIU | published (native) | none | — | CC-BY-4.0 attribution |
| ACE-Step 1.5 | QMC | published | none | — | MIT; Qwen3-Embedding notice; repos moved to `ACE-Music/*` |
| Stable Audio 3 Medium | QMC | published | click-through | — | "Powered by Stability AI"; T5Gemma under Gemma Terms |
| HeartMuLa 3B + HeartCodec | QMC | published | none | — | Llama-3 tokenizer fetched upstream, not re-hosted |
| MiniMax Music 3 (GGUF) | QMC | upstream | click-through | — | not converted |
