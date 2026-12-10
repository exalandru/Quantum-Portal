# Image Upscaling Model Landscape — Reference for Planning

> Moved here on 2026-12-10 from the retired Quantum Image Upscaler repository (merged into Quantum Upscaler).

> Status: research snapshot, December 2026. This file is the reference document for
> engine selection in Quantum Image Upscaler. Facts are sourced from public
> repositories, papers, and the bigger.pics upscaler benchmark (measured 2026-11-05,
> 46 upscalers, same inputs, quality + faithfulness measured separately).
> Anything marked **UNVERIFIED** has no independent measurement yet.

## Evaluation basis

- **bigger.pics benchmark (2026-11-05)**: shrinks sharp originals 4×, optionally adds
  blur/noise/JPEG, upscales 4×, measures reconstruction (LPIPS/DISTS/PSNR/SSIM),
  text legibility (4 OCR engines), invented detail, colour drift, face identity,
  line crispness, artefacts. Quality = text legibility + perceptual similarity +
  fine detail + line crispness. Faithfulness = no invented text/texture, stable
  faces, stable colour. Overall = quality×2 + faithfulness.
- **Community consensus** (chaiNNer / OpenModelDB / phhofm favorites pages) for
  models the benchmark board does not cover (notably the 2026 diffusion models).
- **License check** for local shipping in a commercial macOS app.

Key context: the field split into three families that solve *different* problems:

1. **Discriminative (CNN/Transformer SR)** — faithful reconstruction, fast, small.
   Ceiling on invented detail is low, but nothing is made up.
2. **GAN fine-tunes on real web data** — the current sweet spot for photos: better
   than academic SR models on real-world degradation, still one forward pass.
3. **Generative diffusion SR** — reconstructs plausible high-frequency detail from a
   learned prior. Best on severely degraded input, can invent texture/text, slowest,
   heaviest. The 2025–2026 wave is *one-step* distilled models (OSEDiff → VOSR 2.0 →
   Kandinsky ImageSR 2.0), which made them finally usable in an interactive app.

---

## Tier 1 — Excellent / recommended (ship these)

### 1a. Best discriminative for photos: the "web-photo" GAN/Transformer fine-tunes

Trained by Philip Hofmann (phhofm) on web photos with realistic degradation
(JPEG/WebP recompression, lens blur, noise) rather than clean bicubic shrinks.
These dominate the open-model side of the benchmark board.

| Model | Architecture | Score (overall / quality / faithfulness) | License | Size (fp32) | Speed class |
|---|---|---|---|---|---|
| **4x-Nomos2_hq_drct-l** | DRCT-L fine-tune | **76.9 / 82.2 / 66.3** (best open model) | CC-BY-4.0 | ~50–100 MB | slow-ish (transformer, tile it) |
| **4xRealWebPhoto_v4_dat2** | DAT2 | 74.7 / 83.9 / 56.4 | CC-BY-4.0 | ~60 MB | moderate |
| **spanx4_ch48** (SPAN) | SPAN (NTIRE'24 winner) | 73.6 / 69.6 / **81.6** (most faithful on board) | Apache-2.0 | tiny (~1 MB class) | very fast |
| **4xNomos2_hq_atd** | ATD | 73.1 / 75.9 / 67.7 | CC-BY-4.0 | moderate | slow (ATD is the slowest classic arch) |

**Why these rank first for photos**
- `4x-Nomos2_hq_drct-l` and `4xRealWebPhoto_v4_dat2`: highest quality scores among
  all open models on the measured board; trained on *actually degraded web photos*
  (the failure mode of academic models), so they handle JPEG blocks and lens blur
  instead of copying them into the output.
- `SPAN` is the standout *efficiency* pick: 4th overall with by far the best
  faithfulness (81.6) at a tiny parameter count. NTIRE 2024 Efficient-SR
  1st place (overall + runtime). If the app needs a fast, non-hallucinating
  default, this is it.

**Strengths**: one forward pass, deterministic, no invented text/faces, tiny
download, spandrel/chaiNNer ecosystem already validates every architecture
(DAT, DRCT, SPAN, ATD all supported).
**Weaknesses**: DRCT-L/DAT2 are attention transformers — noticeably slower than
CNNs and need porting work (see integration notes); ceiling on detail for
*severely* degraded input is lower than diffusion.

### 1b. Best classical Transformer SR: SwinIR (reference, not first pick)

| Model | Score | License | Notes |
|---|---|---|---|
| SwinIR-M-x4 (classicalSR-DF2K) | 72.7 / 70.0 / 78.0 | Apache-2.0 (code) | strong on clean shrinks |
| SwinIR-S-x4 (lightweightSR-DIV2K) | 72.0 / 68.0 / 79.9 | Apache-2.0 | |
| SwinIR-L-x4-GAN (realSR-BSRGAN) | 60.7 / 64.6 / 52.9 | Apache-2.0 | |

**Why mid-high, not tier-1 pick**: excellent on clean/shrunk input and on faces
(combo SwinIR + CodeFormer is the community standard for portraits), but the
benchmark notes flag that models trained only on clean shrinks **copy JPEG blocks
and noise into the result** on damaged input. The web-photo fine-tunes above beat
it at exactly that. Keep SwinIR in mind as a *faces* path combined with a face
restorer (CodeFormer/GFPGAN — note GFPGAN is non-commercial-research; CodeFormer
license must be checked before shipping).

### 1c. Best generative/diffusion: VOSR 2.0 and Kandinsky ImageSR 2.0

Neither is on the bigger.pics board (both released/updated after measurement), and
**no independent head-to-head exists** (**UNVERIFIED**). Ranked by architecture
quality, packaging, license, and deployment fit.

| Model | Type | Params | Steps | License | Weights | Standout |
|---|---|---|---|---|---|---|
| **VOSR 2.0** (CVPR 2026) | one-step DiT, **vision-only** (DINOv2 conditioning, no text encoder) | **1.4B** | 1 | repo license — verify weights | DiT + Qwen-Image VAE | best structure/text fidelity per GB; **community MLX port exists** (moonbox-dev/VOSR-MLX on HF) + ONNX port |
| **Kandinsky ImageSR 2.0** (2026-11-24) | one-step DiT fine-tuned from Kandinsky 5.0 Lite, FLUX-schnell VAE | ~4B | 1 | **MIT** (transformer+pipeline); VAE Apache-2.0 | 7.39 GiB BF16; GGUF Q8, INT8, W4A8 builds | ×1/×2/×4 in one checkpoint; **creativity dial 0–8**; 1024px tiling w/ Hann blending built into the official pipeline |

**Why these two, among all diffusion SR**
- Both are **one-step** (single forward pass, no sampling loop) — the 2025–2026
  distillation wave (OSEDiff, TSD-SR, PiSA-SR, OMGSR lineage) that turned diffusion
  SR from "batch job" into "app feature".
- **VOSR 2.0** is the smallest modern DiT (1.4B) with a dedicated fine-structure/
  text-restoration focus, and someone already ported it to **MLX** and ONNX —
  direct fit for an Apple-Silicon native app.
- **Kandinsky ImageSR 2.0** is the most *product-complete*: MIT license, ×1 enhance
  mode, a user-facing creativity control mapped to calibrated timesteps (fidelity
  ↔ invented detail — exactly the UX knob this app should expose), official tiling,
  quantized builds. Weakness: no independent benchmark yet, no paper, 4B weights.
- Kandinsky trains with a Real-ESRGAN-style degradation pipeline + generative
  degradations, DINOv3-based adversarial loss, and frequency-domain losses against
  grid artefacts — i.e. it is explicitly engineered against the failure modes the
  benchmark penalises (invented texture, periodic seams).

**Deployment reality check**: ~2.9 s (×2) / ~8 s (×4) per 1024px tile on an H100;
consumer numbers unknown (**UNVERIFIED**). On Apple Silicon expect the GGUF/quant
routes to matter. Budget this tier as "premium mode", not the default.

### 1d. Anime / illustration track

The photo tier degrades on anime and line art (different statistics: flat color,
hard edges). Dedicated picks:

| Model | Type | Notes |
|---|---|---|
| **Real-ESRGAN_x4plus_anime_6B** | GAN (RRDB), 6B params variant | community default for anime; benchmark faithfulness is poor (22.1) but benchmark inputs are photo-centric — judge on anime samples |
| **Real-CUGAN** (2x/3x/4x, denoise variants) | CNN + denoise | the SVFI/community pick for anime; conservative variant stays close to input |
| **4x-AnimeSharp / NMKD YandereNeo** | ESRGAN fine-tunes | YandereNeo scores 63.5 on the mixed board (higher than the anime-specific official models there) |

Decision for planning: anime is a *profile*, not a separate engine — the app routes
by content type and ships 1–2 anime checkpoints alongside the photo tier.

---

## Tier 2 — Middle / viable but not recommended as core

| Model | Type | Score / status | Why not tier 1 |
|---|---|---|---|
| **Real-ESRGAN x4plus** (2021) | GAN RRDB | 39.3 overall (board), ranked below bicubic-adjacent modern models on quality | The old default, now measurably dated: oversmooths ("plastic look"), oversharpen variants exist but the base model loses to 2024+ web-photo fine-tunes on the same board. Historical/baseline value only. BSD-3, trivial to run — fine as a *fallback*, not a selling point. |
| **Real-ESRGAN general v3 / AnimeVideo v3** | GAN | 29.9 / 29.1 | Same story; AnimeVideo is video-oriented, wrong tool for a still-image app. |
| **HAT** | windowed Transformer | ~57.9 (4xLexicaHAT) | Was the pre-2024 quality ceiling; very slow (0.28 fps class at L), heavy VRAM. Beaten by web-photo fine-tunes at a fraction of the cost. Apache-2.0. |
| **4xNomos2_hq_mosr / _dat2 variants** | MoSR / DAT fine-tunes | 64.2 / 69.3 | Same family as tier-1 picks but lower scores; only interesting as style options (softer/sharper looks). MoSR is 4.3M params / 9.3 MB fp16 — cheapest possible "quality" tier. |
| **OSEDiff / PiSA-SR / TSD-SR** | one-step diffusion LoRA on SD2.1/SD3 | not benchmarked | The lineage that made one-step diffusion SR real, but they need a full SD backbone (GBs) for less capability than VOSR 2.0 / Kandinsky at similar footprint. Historical interest; skip for v1. |
| **waifu2x** | CNN (2017-era) | tiny, MIT | Still fine on clean line art only; nowhere near competitive on photos. No reason to ship in 2026. |
| **GFPGAN / CodeFormer** | face restoration GANs | n/a | Not upscalers. Optional *post-pass* for portrait mode. Check licenses before bundling (GFPGAN: research-only as published). |

---

## Tier 3 — Poor / avoid for this app

| Model | Type | Evidence | Why avoided |
|---|---|---|---|
| **Multi-step diffusion SR: SUPIR, DiffBIR, SeeSR, StableSR, DreamClear, DiT4SR** | multi-step latent diffusion (SD1.5/SDXL/SD2.1 priors) | SUPIR: 50 steps + SDXL + ControlNet + CLIP + face model; SeeSR/DiffBIR: 20–50 steps | Pre-distillation era. Seconds-to-minutes per image, multi-GB backbones, and their perceptual quality is now matched by one-step models at lower cost. SUPIR weights also carry research-license constraints (SDXL/IDEA parts). Research lineage worth knowing, nothing to ship. |
| **FLUX-based SR (FluxSR, DP2O-FLUX, DreamSR)** | one/few-step on FLUX | top perceptual quality in papers | FLUX backbone = ~12B+ params, heaviest possible footprint; overkill ratio vs VOSR 2.0. |
| **Paid APIs (Topaz, Clarity, Ideogram, Bria, fal Creative…)** | hosted | Clarity Crystal tops the *paid* board (79.1); Ideogram redraws faces at default settings | Not local; Ideogram-class failures (identity change, made-up text) are exactly what the faithfulness measurements expose. Relevant only if the product later adds a cloud tier. |
| **ESRGAN/BSRGAN originals, older community .pth (animerd, 4x_ardo, HFA2k, LSDIR)** | misc GAN | 46.6 / 43.3 / 40.2 / 39.1 / 43.0 on board | Measured weak or biased (4x_ardo darkens images per its own author; DRCT-fal shifts colours below bicubic). Noise to filter out when sourcing community checkpoints. |
| **Intel XeSS / DLSS / FSR class** | temporal game upscalers | n/a | Different problem (real-time rendered frames + motion vectors), not file restoration. Listed only to avoid category confusion. |

---

## Cross-comparison summary

| Axis | Web-photo fine-tunes (DAT2/DRCT/SPAN) | SwinIR/HAT (classical SR) | Real-ESRGAN (2021) | VOSR 2.0 / Kandinsky (diffusion) |
|---|---|---|---|---|
| Detail ceiling | high | high (clean input) | medium | **highest** (prior-based) |
| Faithfulness | **high** (SPAN 81.6) | high on clean, poor on damaged | low-medium | dial-dependent (creativity 0–8) |
| Degraded/JPEG input | **designed for it** | copies artefacts | designed for it but dated | handles (trained on Real-ESRGAN-style + generative degradation) |
| Speed | fast (SPAN) → moderate (DAT2/DRCT) | slow | fast | one-step: seconds/tile; multi-step era is dead |
| Weight size | ~1–100 MB | 40–120 MB | ~65 MB | 1.4B (~3 GB) → 4B (7.4 GB BF16, GGUF Q8 smaller) |
| Determinism | yes | yes | yes | yes (single step, no seed-dependent sampling in released pipelines) |
| Face safety | good | good + CodeFormer combo | invented-detail risk | **creativity dial is the safety control**; high creativity changes identity risk |
| License safety | CC-BY-4.0 / Apache-2.0 ✓ | Apache-2.0 ✓ | BSD-3 ✓ | MIT (Kandinsky) / verify (VOSR) |
| Apple-Silicon portability | all spandrel-supported archs, port needed | port needed | trivial (RRDB = plain convs) | VOSR has community **MLX port**; Kandinsky needs DiT+VAE port |

## Implications for QIS planning (not decisions yet)

1. **Engine interface must be model-agnostic** — the tiers are complementary
   (faithful-fast / quality / generative-premium), and one is selected per job,
   possibly auto-routed by content type (photo vs anime vs text-heavy).
2. **The cheap wins first**: SPAN (fast faithful default) + one web-photo fine-tune
   (quality default) cover 80% of use cases with MB-scale weights and a plain
   conv/attention port — same integration class as the QVU engine.
3. **The differentiator is the diffusion tier**: VOSR 2.0 (MLX port exists) is the
   lowest-risk entry; Kandinsky ImageSR 2.0 is the product-richest (creativity
   dial, ×1 mode, MIT) but heaviest and unbenchmarked. Both need a real bake-off
   on representative user images before commitment.
4. **Anime = profile + 1–2 checkpoints**, not a separate engine.
5. **License gate before bundling**: everything tier-1 above is CC-BY/Apache/MIT
   except VOSR weights (verify) and any face-restoration add-on (GFPGAN is
   research-only).

## Open questions for the bake-off phase

- VOSR 2.0 weights license — explicit check required.
- Real throughput/VRAM of VOSR 2.0 and Kandinsky ImageSR 2.0 (GGUF Q8) on the
  target Apple-Silicon config — no public consumer-GPU numbers exist.
- Whether the community VOSR-MLX port is complete/correct enough to build on, or
  only as a reference implementation.
- Face-identity behaviour of both diffusion models at default creativity on real
  user photos (the benchmark's AI-generated-face methodology suggests this is the
  main faithfulness risk).

## Sources

- bigger.pics upscaler benchmark + method page (measured 2026-11-05, CC BY 4.0)
- Phhofm/models releases (4xRealWebPhoto_v4_dat2, 4xNomosWebPhoto series, arch
  speed table), OpenModelDB, chaiNNer/spandrel architecture support list
- SPAN: github.com/hongyuanyu/SPAN (Apache-2.0, NTIRE 2024 ESR winner)
- VOSR / VOSR 2.0: github.com/cswry/VOSR (CVPR 2026), moonbox-dev VOSR-MLX &
  VOSR-ONNX on HuggingFace
- Kandinsky ImageSR 2.0: kandinskylab.ai model page, github.com/kandinskylab/
  kandinsky-image-sr, HF kandinskylab/Kandinsky-ImageSR-2.0 (MIT + Apache VAE)
- One-step diffusion lineage: OSEDiff (NeurIPS'24), TSD-SR, PiSA-SR, OMGSR,
  FiDeSR (arXiv 2603.02692); ScaleSR (arXiv 2612.01466); XSR (arXiv 2612.00983)
- SVFI SR-model docs (anime vs IRL model taxonomy), phhofm.github.io/upscale
  favorites (SwinIR+CodeFormer, Real_HAT_GAN, AnimeSharp recommendations)