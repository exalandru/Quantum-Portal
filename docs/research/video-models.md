# Open-weights video models — landscape survey for QFM (native macOS / MLX Swift)

> Moved here on 2026-12-10 from the retired Quantum Film Maker repository (its video engine now lives in Quantum Image Studio). "QFM" below means the video side of QIS.

Survey date: 2026-12-02. All facts below were pulled live (HF API `?blobs=true`, raw GitHub files, vendor pages) on that date unless tagged otherwise.
Speed labels: **[3P]** = third-party report, not measured by us; **[inferred]** = our arithmetic from step counts / sizes; no speed in this file was measured by us.
Target: M3 Ultra, 96 GB unified memory.

---

## 1. Summary verdict table

User is CET (Europe) — **territory clauses matter**: MiniMax H3 and HunyuanVideo licences exclude the EU (and UK, South Korea; H3 also the USA). Licence column is from the LICENSE file actually read.

| # | Model (HF repo) | Params | Modes | Native audio | Shipped steps/guidance → fwd passes per clip | Weights (HF blobs) | Licence / gating | Mac port | Verdict |
|---|---|---|---|---|---|---|---|---|---|
| 1 | **LTX-2.5** `Lightricks/LTX-2.5` | 22B DiT + Gemma 4 12B TE | T2V, I2V, first/last/keyframes, A2V, retake/extend, V2V via IC-LoRAs, HDR/EXR, multishot, auto-duration | **Yes (joint A+V, 48 kHz)** | distilled: 8 + 3 steps, no CFG → **11 passes** | distilled DiT 42.0 GB bf16 (21.5 int8) + TE 26.3 + VAEs 1.8 + upscaler 1.0 ≈ 66 GiB | LTX-2.x Community: free <$10M revenue; sanctions-only territory clause; **auto-gated** | ltx-2-mlx (Py), ltx-2-mlx-swift (Swift, parity-tested), mlx-video PR #52 | **ADD (primary)** |
| 2 | LTX-2.3 `Lightricks/LTX-2.3` | 22B + Gemma 3 12B (separate) | same family, fewer IC-LoRAs | Yes | distilled 8+3 (mlx ports), dev 30 steps CFG | 46.2 GB single-file (+Gemma 3) | LTX-2 Community ($10M), **not gated** | mlx-video (Blaizzy), many | keep as ungated fallback |
| 3 | **Kandinsky 6.0 Lite distill** `kandinskylab/Kandinsky-6.0-Lite-distill-5s-Diffusers` | 3B (Pro = 29B) | T2AV, TI2AV (first frame) + VSR upscalers | **Yes (44 kHz, lip-sync)** | 10 steps, guidance 1.0 → **10 passes** | 26.7 GB total (DiT 6.4) | **MIT**, ungated | `VVladTech/Kandinsky-6.0-Lite-distill-5s-MLX` (0 likes, unverified) | **ADD (small/fast tier)** |
| 4 | **HunyuanVideo-1.5** `tencent/HunyuanVideo-1.5` | 8.3B | T2V, I2V, 480/720p, SR to 1080p | no | 50 steps CFG 6 → 100 passes; cfg-distill 50; 480p I2V step-distill **8–12** | per-variant DiT 33.3 GB (bf16) + VAE 5 GB + TE | Tencent Hunyuan Community — **excludes EU/UK/South Korea** | `PocketAiHub/HunyuanVideo-1.5-Distilled-MLX` (5 likes) | **Skip for EU user** (licence) |
| 5 | **LongCat-Video** `meituan-longcat/LongCat-Video` | 13.6B | T2V, I2V, **video continuation (minutes-long)** | no (Avatar variants: audio-driven) | 50 steps CFG 4.0 → 100 passes; with `cfg_step_lora` 16 steps CFG 1.0 → **16**; + refinement LoRA to 720p/30fps | 83.3 GB (DiT 54.3, TE 22.8 umT5-XXL) | **MIT**, ungated | `mlx-community/LongCat-Video-q8` (3 likes), Avatar-1.5/1.6 MLX | **Candidate: extension/long video** |
| 6 | **Wan 2.2 family** `Wan-AI/Wan2.2-*` | A14B (MoE 2×14B experts) / TI2V-5B | T2V, I2V, TI2V, S2V (audio), Animate, Animate-2, Dancer | S2V takes audio in; no generated audio | A14B: 40 steps CFG(3.0/4.0, 3.5/3.5) → 80 passes; Lightning LoRA 4 steps → **4**; 5B: 50 steps CFG 5.0 → 100 | A14B 126 GB (both experts, bf16); 5B 34 GB | **Apache-2.0**, ungated | mlx-video (Wan2.1/2.2 incl. Lightning LoRA), `Anes1032/Wan2.2-*-mlx-q8` | already in catalogue; **Wan 2.5/2.6/2.7/3.0 are API-only** |
| 7 | **Wan2.2-Animate-2-14B** | 14B | character animation/replacement from driving video | no | distilled: 10 steps, no CFG → **10** (base 40) | 82.5 GB repo (DiT 32.8 bf16) | Apache-2.0 | none found | optional V2V/animation |
| 8 | **SkyReels-V3** R2V-14B / V2V-14B / A2V-19B (`Skywork/…`) | 14B / 14B / 19B | R2V (subject refs), extension 5–30 s, shot-switch, **talking avatar (audio ≤200 s)** | A2V = audio-driven | A2V script: 4 steps, text/audio guide 1.0 → **4**; R2V/V2V steps live inside pipeline module (not read) | R2V 51.8 GB; A2V 56.0 GB; V2V 69.0 GB | Skywork licence (`other`; keyword grep found no territory/revenue clause — read it fully before shipping) | none found | already have R2V; add V2V/A2V if wanted |
| 9 | **MiniMax H3** `MiniMaxAI/MiniMax-H3` | 33B DiT, Qwen3-VL-32B TE | T2V, I2V, first/last (FL2VA); Ref2VA (≤9 img, ≤3 vid, ≤3 audio); to 768p base, 2K regenerate | **Yes, stereo 32 kHz** | CFG-distilled; step count not in README (unread) | 498.5 GB repo; each checkpoint ≈143 GB bf16 | MiniMax H3 Community: **excludes EU, UK, South Korea, USA**; $20M-revenue clause; HK law; ungated | existing 4-bit port; ltx-video-mac uses `h3.c` | **LEGAL RED FLAG for EU users** (already in catalogue) |
| 10 | **Vimoo 1.0** `Vimoo-AI/Vimoo-1.0-Video` (+Lite) | 11.7B each (T2V and I2V separate); Lite ≈9.5B | T2V, I2V, 720p/24fps, 121 frames | no | distilled LoRAs exist for ComfyUI/MLX only; base steps not read | 46.8 GB (Lite 19.3) | **Apache-2.0**, ungated | **official `Vimoo-AI/Vimoo-1.0-MLX`** + `Vimoo-1.0-Lite-MLX` (21.6 GB) | **Watch** (new, no 3P benchmarks) |
| 11 | **daVinci-MagiHuman** `GAIR/daVinci-MagiHuman` | 15B single-stream | T2AV/I2AV, human-centric | **Yes** | base+distilled+SR (steps not read) | 216 GB repo | Apache-2.0 | none found | niche (talking humans) |
| 12 | MAGI-2-preview `sand-ai/MAGI-2-preview` | 114B MoE, 6B active | T2AV/I2AV | Yes | 2-stage + refiner | 306.7 GB | Apache-2.0 | none | **Too big** (README: 8× Hopper GPUs) |
| 13 | Apple FastFrames-S/L `apple/FastFrames-*` | 1.3B / 14B (Wan2.1-14B distill) | T2V, 832x480, 81 f @ 16 fps, causal 2-step | no | 2 steps (!) | S 1.8 GB (+base), L 28.6 GB DiT | **Apple AMLR: research only** | CUDA-only code | **Exclude** (non-commercial) |

### Recommended shortlist (details in §2/§3)
1. **LTX-2.5 distilled** (add; joint audio-video, keyframes, A2V, extend/retake, IC-LoRAs). Needs HF-token + licence screen.
2. **Kandinsky 6.0 Lite distill** (MIT, 3B, audio, 10 steps — fast tier that will actually run on Mac in modest time).
3. **LongCat-Video** (MIT, 13.6B, continuation = video extension; 16-step LoRA path).
4. Keep **Wan 2.2** (Apache-2.0; Lightning 4-step) and **SkyReels V3** (R2V; optionally V2V extension and A2V avatar).
5. Re-assess **MiniMax H3** for EU distribution (licence excludes EU/UK/US/KR).

---

## 0. Headline correction on "LTX 2.5"

**LTX-2.5 exists and has open weights** (HF `Lightricks/LTX-2.5`, last modified 2026-11-26, 13.7k likes, GitHub `Lightricks/LTX-2` README now says "LTX-2.5 is the recommended model"). It is **gated (`gated: auto`)** — user must accept terms on HF and use a Read token. Newest open LTX release = LTX-2.5 (plus `LTX-2.5-Diffusers` updated 2026-11-30, and `LTX-2.5-Pre-Trained` base, 2026-11-26).

---

## 2. LTX section (detailed)

### 2.1 Lineage (all under huggingface.co/Lightricks)
| Release | Repo | Params | Text encoder | Licence | gated |
|---|---|---|---|---|---|
| LTX-Video (v1) 0.9.x | `Lightricks/LTX-Video`, `-0.9.8-13B-distilled` | 2B / 13B | T5-XXL | OpenRAIL-style (legacy, not re-read) | no |
| LTX-2 | `Lightricks/LTX-2` | 19B | Gemma 3 12B | LTX-2 Community Licence | `None` (open) |
| LTX-2.3 | `Lightricks/LTX-2.3` (+`-fp8`, `-nvfp4`) | 22B | Gemma 3 12B (separate download, Google licence) | LTX-2 Community Licence (`LICENSE-2`) | **gated: False** |
| **LTX-2.5** | `Lightricks/LTX-2.5` (+ `-Diffusers`, `-Pre-Trained`) | **22B** | **Gemma 4 12B fine-tuned for LTX, projection bundled** (`gemma4-12b-ltx-v1`; stock Gemma 4 is NOT a substitute) | **LTX-2.x Community Licence** (`LICENSE-2_x`, dated 2026-08-11, amended 2026-11-11) | **auto-gated** |

No "LTX-2.4" repo on HF, but `ltx_pipelines/utils/constants.py` has `LTX_2_4_PARAMS` (version-detect rows for 2.3/2.4 only; 2.5 inherits via "newest known generation" fallback).

### 2.2 LTX-2.5 files (`Lightricks/LTX-2.5`, per-component layout, sizes from HF blobs API)
| Component | File | Size |
|---|---|---|
| Transformer dev (guided 2-stage) | `diffusion_models/ltx-2.5-22b-dev-transformer-bf16.safetensors` | 42.02 GB |
| Transformer dev int8 convrot (Comfy) | `...-dev-transformer-comfy-int8-convrot.safetensors` | 21.5 GB |
| **Transformer distilled** | `...-distilled-transformer-bf16.safetensors` | 42.02 GB |
| Distilled int8 convrot / **nvfp4** | `...-comfy-int8-convrot` / `...-nvfp4` | 21.5 / 18.72 GB (nvfp4 = NVIDIA-only) |
| Text encoder (Gemma 4 12B + proj) | `text_encoders/gemma4-12b-with-proj-ltx-2.5-bf16.safetensors` | 26.26 GB (int8 convrot 15.37 GB) |
| Video VAE, diffusion decoder (NADiffusionDecoder) | `vae/ltx-2.5-video-vae-bf16.safetensors` | 1.47 GB |
| Video VAE, conv decoder (lighter) | `vae/ltx-2.5-video-vae-conv-bf16.safetensors` | 1.45 GB |
| Audio VAE (+vocoder) | `vae/ltx-2.5-audio-vae-bf16.safetensors` | 0.36 GB |
| Spatial upscaler x2 | `latent_upscale_models/ltx-2.5-latent-spatial-upscaler-x2-bf16-1.0` | 1.0 GB |
| Temporal upscaler x2 (2x/4x fps in DFR) | `...temporal-upscaler-x2-bf16-1.0` | 0.26 GB |
| Distilled LoRA (rank 450; for dev-model 2-stage) | `loras/ltx-2.5-22b-distilled-lora-450-bf16` | 8.9 GB |
| Duration head (auto clip length from prompt) | `model_patches/ltx-2.5-duration-head-bf16` | ~0 GB |

Official quick-start download (distilled transformer + Gemma4 + both VAEs + spatial upscaler) ≈ **66 GiB** (README). Other repos: `LTX-2.5-Pre-Trained` (46.2 GB base `ltx-2.5-22b-pt-bf16` + 23.9 GB gemma4 packed — for fine-tuning); `LTX-2.5-Diffusers` (diffusers layout, has `prompt_enhancer/` ≈10 GB, `diffusion_decoder`, `latent_upsampler`, `temporal_latent_upsampler`, `duration_head`).

### 2.3 Capabilities
- **Joint audio+video generation** in a single DiT (synchronised dialogue/SFX/music; stereo 48 kHz per community port docs [3P]). Audio-to-video (`A2VidPipelineTwoStage`), Dub-It (lip-sync-preserving re-voicing; IC-LoRA exists for 2.3 `LTX-2.3-22b-IC-LoRA-DubIt`, none for 2.5 yet per [3P] dgrauet README).
- Modes in the official pipelines: T2V, I2V (image conditioning, first/last frame), **Keyframe interpolation** (TI2VidTwoStages), A2V, **Retake** (regenerate a time region = extension/edit), V2V via IC-LoRA, HDR (SDR→HDR, EXR out), DFR (production path, optional 2x/4x fps via temporal upscaler, UHD 4K 3840x2176), auto-duration (duration head), prompt enhancement (`enhance_prompt`).
- Native multishot prompts (model-controlled cut timing) [3P: mlx-video PR #52 notes].
- Resolution/fps/length: frames on `8k+1` grid, dims divisible by 64 (128 for 2x spatial upscaling in DFR); defaults 24 fps, 121 frames (≈5.04 s); DFR default output 1024x1536; up to 3840x2176. Max duration not fixed by script (duration head + chunking exist); community tests go to 241 frames [3P].
- **IC-LoRAs / control LoRAs on HF for 2.5** (all gated=None, under Lightricks): Alpha-Gen (RGBA), Ingredients (subject/multi-reference), Layout-To-Render, Pixel-Spatial-Upscaler (also the DFR detailer), Refine-Details, Restore, Colorization, Clean-Plate, Deblur, Day-To-Night, Decompression, Water-Simulation, SDR-To-HDR, LoRA Slow-Motion-Control, LoRA Cinemagraph. For 2.3: Union-Control, Motion-Track-Control, Foley-V2A, DubIt, HDR, Relight, In-Outpainting, Instant-Shave, etc. For LTX-2 (19B): Canny/Depth/Pose/Union/Detailer + 7 camera-control LoRAs (Dolly In/Out/Left/Right, Jib Up/Down, Static). Note: LoRAs are model-generation specific.

### 2.4 Shipped inference parameters (read from `Lightricks/LTX-2` main, `ltx_pipelines/utils/constants.py` + `distilled.py`)
- **DistilledPipeline** (what the quick-start uses): fixed sigmas `DISTILLED_SIGMA_VALUES = [1.0, .99375, .9875, .98125, .975, .909375, .725, .421875, 0.0]` → **8 steps stage 1** at half res (e.g. 512x768→ final 1024x1536 on DFR default; stage-1 = height//2,width//2); stage 2 `[0.909375, .725, .421875, 0.0]` → **3 steps** at full res after the x2 latent spatial upscaler (README text says "4 steps stage 2" counting 4 sigma values; code = 3 transitions). **Guidance: none** (no CFG/STG in distilled path; single transformer pass per step). Sampler: **euler-ancestral** (eta=1, s_noise=1) from version ≥2.5 (`ANCESTRAL_SAMPLER_SINCE_VERSION=(2,5)`).
  → **Forward passes/clip = 8 (half-res) + 3 (full-res) = 11** transformer passes (+ Gemma4 encode once, + VAE decode, + audio decode). [inferred from code]
- **Guided dev pipelines (TI2VidTwoStages)**: inherited params `LTX_2_3_PARAMS`: 30 steps, video CFG 3.0 / STG 1.0 (block 28) / rescale 0.7 / modality 3.0; audio CFG 7.0 / STG 1.0. CFG+STG+modality ⇒ up to 3–4 passes per step (≈90–120 passes stage 1) + distilled-LoRA stage 2. **HQ preset** (res_2s sampler): 15 steps, CFG 3.0, STG off, stage-1 960x544 (`LTX_2_3_HQ_PARAMS`). Whether these are the exact 2.5 constants was not confirmed in code (2.5 inherits from 2.3 row) [inferred].
- Image conditioning CRF 33 (2.3/2.5 default), 18 for 2.4.

### 2.5 Licence (read `LICENSE-2_x`, "LTX-2.x Community License Agreement", 2026-08-11 amended 2026-11-11)
- Free for any purpose **except** *Entities with annual revenue ≥ US$10,000,000* (aggregated with subsidiaries/affiliates) — those need a paid Commercial Use Agreement (licensing@ltx.io) for any use other than "Non-Commercial Purpose". Applies to the weights **and Derivatives** (incl. fine-tunes, LoRAs, distillations, synthetic-data-trained models). LTX-2.3 licence (`LICENSE-2`) has the same $10M threshold.
- Non-commercial carve-out for big entities: personal hobby use, or testing/evaluation in non-production.
- Attachment A = acceptable-use restrictions (must be flowed down to users).
- §7 Export controls/sanctions: no use by persons in comprehensively-sanctioned territories / on US restricted lists. **Territory clause = sanctions only** (no EU/other territory carve-out found in text).
- Code in `Lightricks/LTX-2` GitHub = Apache-2.0 (weights are not).
- Gemma: LTX-2.3 needs Google's Gemma 3 (Google terms). LTX-2.5 bundles a fine-tuned Gemma 4 12B inside the Lightricks repo (distribution is under the LTX-2.x licence; Gemma 4 upstream terms not re-verified here).
- **QFM implication:** a distributable app cannot bundle weights (gated + licence acceptance); must download from HF with the user's own accepted token, show licence, and warn ≥$10M-revenue entities.

### 2.6 Mac / MLX ports (all third-party)
- **Python `Blaizzy/mlx-video`**: LTX-2/2.3 supported; LTX-2.5 under review in PR #52 (https://github.com/Blaizzy/mlx-video/pull/52) [3P: kiarina/kiapi README]; modelfit blog says mlx-video README doesn't yet mention 2.5.
- **`dgrauet/ltx-2-mlx`** (pure MLX, LTX-2.3 & 2.5): `--distilled`, `--two-stage`, `--two-stages-hq`, `--one-stage`, `--dfr`, `a2v`, `retake`, `extend`, `ic-lora`, `hdr-ic-lora`, auto-duration. Weights: `dgrauet/ltx-2.5-mlx-q8`, `MrMofer/ltx-2.5-mlx-q8`, `mlx-community/LTX-2.5-22B-Distilled-DiT-MXFP4-6bit-8bit-Calibrated` (13.2 GB DiT).
- **`xocialize/ltx-2-mlx` (branch `ltx-2.5`) + Swift port `xocialize/ltx-2-mlx-swift`** — per its HF card (`mlx-community/ltx-2.5-mlx`, status 2026-08-13) a **Swift-MLX port that generates end to end incl. DFR**, parity-gated vs PyTorch (text-encoder cosine 0.99998). **This is the most relevant prior art for a native MLX-Swift engine** (check its licence before reuse).
- `james-see/ltx-video-mac`: native SwiftUI macOS app that already wraps LTX-2/2.3/2.5 + MiniMax H3 (competitor/reference). Packs: `notapalindrome/ltx25-mlx` (~110 GB w/ dev LoRA, bf16), `...-ditq8`.
- `zero0303/ltx-2.5-mlx-dynamic-8bit`: streaming, 9.3 GB peak.
- **Speed reports [3P]:** M3 Max 128 GB, 704x480, 4.04 s clip (97 frames), one-stage 8 steps: **619.57 s** (vanch007 benchmark, via modelfit.io blog) — note: that is a slow early port. M5 24 GB streamed, 1024x576 121 frames: **440 s** (zero0303 card; stage-1 16 s/step @512x288, stage-2 72 s/step @1024x576). No M3 Ultra number found. [inferred] M3 Ultra has ~2x M3 Max memory bandwidth (819 vs 400 GB/s) and ~2x GPU cores; expect large improvement over the M3 Max figure but still minutes, not seconds, per 5 s clip.
- Memory [inferred]: bf16 distilled DiT 42 GB + Gemma4 26 GB ≫ comfortable in 96 GB only if the encoder is evicted after prompt encoding (community measured 40.7 GB peak with DiT evicted around encoding at 448x320x9f [3P modelfit]); q8 DiT ≈ 21.5 GB, MXFP4/Q6/Q8 mixed 13.2 GB.

### 2.7 Verdict for LTX
Add **LTX-2.5 distilled** (22B, T2V/I2V/first+last/A2V, joint audio) as the main new model; keep LTX-2.3 as legacy-ungated fallback (no HF login needed, Gemma 3 separate). Gate: HF token flow + licence screen.


---

## 3. Per-candidate notes

### 3.1 Kandinsky 6.0 Video (KandinskyLab / Sber) — Lite 3B, Pro 29B
- Repos: `kandinskylab/Kandinsky-6.0-Lite-distill-5s-Diffusers` (26.7 GB; DiT 6.4 GB), `…Lite-5s-Diffusers` (27.8 GB, DiT 7.5 GB), `…Pro-distill-5s-Diffusers` (80.6 GB, DiT 60.3 GB), `…Pro-5s-Diffusers`, pretrain variants, VSR (video super-res) repos (`Kandinsky-6.0-VSR-*`, `-2.0-distilled2steps`), `Kandinsky-S2V-1.0-*` (speech-to-video), `Kandinsky-WM-1.5-AV` (112.8 GB world-model AV). All ungated, MIT. Updated 2026-10-12 (6.0) → 2026-12-02 (VSR).
- Components (model_index.json): `Kandinsky6Transformer3DModel`, **VAE = `AutoencoderKLHunyuanVideo`** (HunyuanVideo-style 3D VAE, 1.0 GB), **text encoders = Qwen2.5-VL (7B, hidden 3584) + CLIP text**, audio = `MMAudioVAE` + `MMAudioVocoder` (44 kHz), scheduler `PiflowScheduler`.
- Shipped example (README): `height=480,width=864,num_frames=121,num_inference_steps=10,guidance_scale=1.0`, 24 fps → 5 s with synchronized audio; non-distilled checkpoints use **50 steps, guidance 5.0**. Modes: T2AV, TI2AV (first frame, centre-cropped), `sample_audio=False` for video-only. VSR plug-in raises to 1920x1080.
- **Passes/clip:** distilled Lite = 10; Pro distilled 10 (but 60 GB DiT); base = 50×2 = 100 [inferred].
- Kandinsky 6.5 (announced 2026-11-26) is **not open** (GigaChat only); only SR 2.0 weights released [3P: opensourcegen.com].
- Mac: `VVladTech/Kandinsky-6.0-Lite-distill-5s-MLX` exists (0 likes, unverified); `goodmai/Kandinsky-5.0-T2V-Lite-PV-MACaQ-4bit-MXFP4-MLX`; INT8/GGUF repos for CUDA/ComfyUI. No speed report found.
- Porting note: needs Qwen2.5-VL encoder in MLX Swift (exists in mlx-swift-examples as a VLM), Hunyuan-style 3D VAE, MMAudio VAE/vocoder.

### 3.2 LongCat-Video (Meituan) — 13.6B, MIT
- `meituan-longcat/LongCat-Video` (83.3 GB: DiT 54.3, **text encoder UMT5-XXL** (`google/umt5-xxl`) 22.8 GB, VAE 0.5 GB = **Wan-family VAE**, LoRAs `cfg_step_lora` 2.5 GB and `refinement_lora` 3.2 GB). README credits Wan and UMT5-XXL. MIT, ungated, 2025-10-29.
- Script `run_demo_text_to_video.py`: base = 480x832, 93 frames, **50 steps, guidance 4.0**, 15 fps; distill path = `cfg_step_lora` + **16 steps, guidance 1.0**; refinement = `refinement_lora` (50 steps in script, spatial/temporal refine to 720p, 30 fps). → **100 passes (base), 16 (LoRA)** + refine stage.
- Modes: T2V, I2V, **Video-Continuation** (minutes-long, no colour drift per README), Block Sparse Attention for speed. Avatar line: `LongCat-Video-Avatar` 1.0 → 1.5 (2026-05-21) → **1.6 (2026-11-13, MIT, 77.6 GB incl. int8 base)**: audio-driven talking humans, multi-person.
- Mac: `mlx-community/LongCat-Video-q8`, `mlx-community/LongCat-Video-Avatar-1.5-{bf16,q4}-dmd-merged`, `fedeinfe/LongCat-Video-Avatar-1.6-MLX-bf16`. No speed report found.

### 3.3 HunyuanVideo-1.5 (Tencent) — 8.3B
- `tencent/HunyuanVideo-1.5` (371.8 GB: ≥11 DiT variants × 33.3 GB — 480p/720p T2V/I2V, cfg-distilled, 480p I2V step-distilled, 720p sparse, SR 720p/1080p; VAE 5.0 GB, 16× spatial/4× temporal 3D-causal). Text side: byT5 glyph input confirmed in README; main LLM encoder (Qwen2.5-VL-7B per upstream knowledge) not re-verified here.
- Shipped table (README): 480p/720p: CFG 6, 50 steps (flow shift 5/9/7); CFG-distilled CFG 1 (50 steps, 2× speed); **480p I2V step-distilled: 8–12 steps, CFG 1**. 121 frames default.
- Licence: "DOES NOT APPLY IN THE EUROPEAN UNION, UNITED KINGDOM AND SOUTH KOREA" + >100M MAU clause. **Cannot be offered to EU users.**
- Mac: `PocketAiHub/HunyuanVideo-1.5-Distilled-MLX` (unverified, 5 likes).

### 3.4 Wan 2.2 family (Alibaba, Apache-2.0)
- Script configs (`wan/configs`, read): A14B T2V `sample_steps=40, shift 12, guide (3.0 low,4.0 high), boundary 0.875`; A14B I2V `40 steps, shift 5, guide (3.5,3.5), boundary 0.9`; TI2V-5B `50 steps, shift 5, guide 5.0, 121 frames, 24 fps, VAE stride 4×16×16`; S2V-14B `40 steps, guide 4.5, shift 3`; Animate-14B `20 steps, guide 1.0, 77 frames, 30 fps`.
- Components: **UMT5-XXL** (`models_t5_umt5-xxl-enc-bf16.pth`, 11.4 GB) for all; **Wan2.1 VAE** (0.5 GB, 4×8×8) for A14B/S2V/Animate; **Wan2.2 VAE** (2.8 GB, 4×16×16) for TI2V-5B. A14B = two 14B experts (high-noise + low-noise, switch at boundary) → 126 GB bf16, but only one expert active per step.
- Lightning (`lightx2v/Wan2.2-Lightning`, Apache-2.0, 42 GB total incl. fused variants): 4-step LoRAs for I2V-A14B (`Seko-V1`, 1.2 GB per expert) and T2V (`250928`, `Seko-V1.1`) → **4 forward passes** at CFG 1 (2 per expert) [inferred].
- Newer open Wan: **Wan2.2-Animate-2-14B** (2026-07-14; distilled variant 2026-08-07: 10 steps no CFG; Apache), **Wan-Dancer-14B** (2026-07-10, music/dance, Apache; `global_model`+`local_model` 34.5 GB each), `Wan2.2-S2V-14B` (audio-driven, 49 GB). **Wan 2.5 / 2.6 / 2.7 / 3.0 are API-only; no weights** (checked: HF org lists none; multiple 3P sources + vendor posts; GitHub Wan3.0 repo has only README+LICENSE).
- Mac: mlx-video supports Wan2.1/2.2 incl. TI2V-5B, I2V-14B and Lightning LoRA (README); community q8 conversions (`Anes1032/Wan2.2-TI2V-5B-mlx-q8`, `…I2V-A14B-mlx-q8`, `AITRADER/Wan2.2-T2V-A14B-mlx-8bit`, `goodmai/…MXFP4`).

### 3.5 SkyReels-V3 (Skywork)
- `Skywork/SkyReels-V3-R2V-14B` (51.8 GB; `transformer` 28.6 GB, TE sharded 22.8 GB, VAE 0.5 GB), `…-V2V-14B` (69.0 GB, `transformer` + `shot_transformer`), `…-A2V-19B` (56.0 GB; 4 shards, chinese-wav2vec2-base, **Wan2.1 VAE**, CLIP ViT-H/XLM-R, UMT5-XXL). Wan-lineage (VAE `Wan2.1_VAE.pth`, `umt5-xxl`). All 720p, 24 fps (A2V 25 fps), recommended 5 s clips.
- Modes (README/script): R2V (≤ multiple subject images), single-shot extension **5–30 s**, shot-switching extension (cut-in/out, shot/reverse-shot, ≤5 s), talking avatar from portrait + audio (**≤200 s**), `frame_num 81`.
- Script `generate_video.py` (A2V): `sampling_steps=4, text_guide_scale=1.0, audio_guide_scale=1.0, shift 11` → **4 passes** per 81-frame segment (segments chained). R2V / extension step counts are inside `reference_to_video`/extension modules — not read.
- Licence: `other / skywork-license` (file read by keyword grep only; no territory/revenue keyword hit — read in full before shipping).

### 3.6 MiniMax H3 (already in catalogue) — new facts
- `MiniMaxAI/MiniMax-H3` (ungated, 2026-07-28, 6.7k likes, 498.5 GB for FL2VA + Ref2VA checkpoints). 33B dense single-stream DiT (≈13B in AdaLN branches), **text encoder = Qwen3-VL-32B (layer-50 hidden states)**, VAE f16t4d24 (16× spatial, 4× temporal, 24 ch) + stereo audio VAE (32 kHz, 40 Hz latents). CFG-distilled weights. Output 4–15 s, 24 fps, 768p base + H3-Regenerate-2K stage. H3-Context-IR prompt processor is hosted-only (not in the open release).
- **Licence excludes EU, UK, South Korea, USA**; any use "outside the Applicable Territory" is unauthorised, incl. Outputs; $20M yearly revenue → separate authorisation; HK law.
- Ecosystem: pi-H3 2/4-step adapters (Lakonik, MiniMax H3 licence; 3.8 s per 5 s clip on B200 [3P, vendor blog]), `larryvrh/MiniMax-H3-Turbo-Lora`, `multimodalart/MiniMax-H3-Pruned`.

### 3.7 Others worth knowing
- **Vimoo 1.0** (`Vimoo-AI`, Apache-2.0, 2026-10): two-stream MMDiT 40 blocks, ≈11.7B each for T2V and I2V; text = **Qwen2.5-VL-7B-Instruct + Glyph encoder**, **Wan 2.2 VAE** (32×32×4 stated for Lite spatiotemporal compression), 1280x720 / 121 f / 24 fps; has an *official MLX repo* (`Vimoo-AI/Vimoo-1.0-MLX`) and Lite-MLX weights (21.6 GB, with a distilled LoRA). Too new for independent quality reports.
- **daVinci-MagiHuman** (GAIR, Apache-2.0, 15B single-stream, A+V, "5 s 1080p in 38 s on H100" [vendor claim], base/distilled/SR checkpoints, 216 GB repo).
- **SCAIL-2** (`zai-org/SCAIL-2`, MIT, 2026-06): end-to-end character animation / replacement; Wan VAE + UMT5 bundled; 512p/704p; 82.5 GB (65.6 GB FSDP checkpoint).
- **Sulphur-2/3** (`SulphurAI/*`, many community merges): LTX-2.3 fine-tunes (46.1 GB bf16; distill LoRA on `ltx-2.3-22b-distilled`) — derivatives inherit the LTX licence incl. §1.5/§2.1 derivative terms. **Phai-M1** (`PhaiModelLab/Phai-M1`) is an LTX-2.5 SFT, licence follows LTX-2.5 (HF licence field empty) [3P].
- **Apple FastFrames** (2 steps, causal, 480p) is licence-blocked (AMLR research-only; LingBot part CC BY-NC-SA) and CUDA-only.
- **Cosmos Predict 2.5** (`nvidia/Cosmos-Predict2.5-14B`, 57.5 GB, NVIDIA Open Model Licence): world/physical-AI video, not a cinematic-studio fit.

---

## 4. Left out and why (one line each)
- Wan 2.5 / 2.6 / 2.7 / 3.0 — API-only, no open weights.
- Kandinsky 6.5 Video — GigaChat-only; only SR 2.0 weights are open.
- HunyuanVideo-1.5 — excellent specs but licence excludes EU/UK/South Korea (kept in table for non-EU users).
- MAGI-2-preview (114B MoE, 306.7 GB, README wants 8 Hopper GPUs) and MAGI-1 (24B, 246 GB, GPU-cluster targeted) — too heavy for 96 GB unified memory in any practical precision.
- Apple FastFrames — research-only licence, CUDA-only.
- Mochi-1 (`genmo/mochi-1-preview`, 2024), CogVideoX, Pyramid-Flow, SVD, AnimateDiff, zeroscope, StepVideo-T2V, original HunyuanVideo/I2V — superseded by the above (age; not re-evaluated in detail).
- Step-5-Preview — an LLM, not video.
- Wave Forcing (SJTU, 1.3B Wan2.1-based streaming, Apache-2.0) and Sana-Video/LiteRT/QNN builds — research/edge ports, no Mac path.
- Matrix-Game 3.0/4.0, HunyuanWorld-Voyager, LingBot-World, Kandinsky-WM — world/game models, not clip generation.
- Community merges (10Eros, Sulphur merges, PinkCherry, "Rapid-AllInOne", FusionX, uncensored fine-tunes) — derivatives; legal status inherits base licence and moderation/NSFW content risk; not curated.
- Cosmos-Predict — physical-AI niche.
- LTX-Video v1 (0.9.x, 2B/13B) — superseded by LTX-2.x; still ungated but no audio.

---

## 5. Sources (all accessed 2026-12-02)
HF API (listing / blobs): https://huggingface.co/api/models?author=Lightricks · https://huggingface.co/api/models/Lightricks/LTX-2.5?blobs=true · …/Lightricks/LTX-2.5-Diffusers · …/Lightricks/LTX-2.5-Pre-Trained · …/Lightricks/LTX-2.3 · https://huggingface.co/api/models?pipeline_tag=text-to-video&sort=likes|trendingScore|lastModified · …pipeline_tag=image-to-video… · https://huggingface.co/api/models/{MiniMaxAI/MiniMax-H3, Wan-AI/Wan2.2-*, tencent/HunyuanVideo-1.5, meituan-longcat/LongCat-Video, kandinskylab/Kandinsky-6.0-*, Skywork/SkyReels-V3-*, apple/FastFrames-*, sand-ai/MAGI-2-preview, GAIR/daVinci-MagiHuman, zai-org/SCAIL-2, Vimoo-AI/*, lightx2v/Wan2.2-Lightning}?blobs=true
LTX: https://github.com/Lightricks/LTX-2 (README.md, LICENSE-2_x, LICENSE-2, packages/ltx-pipelines/src/ltx_pipelines/{distilled.py,utils/constants.py}, packages/ltx-pipelines/docs/pipelines.md) · https://huggingface.co/Lightricks/LTX-2.5 (README gated — unreadable without login; file list via API) · https://ltx.io
Licences read: LTX LICENSE-2_x/LICENSE-2 (raw GitHub) · https://huggingface.co/MiniMaxAI/MiniMax-H3/raw/main/LICENSE · https://raw.githubusercontent.com/Tencent-Hunyuan/HunyuanVideo-1.5/main/LICENSE · Gemma terms https://gemma.ai/resources/terms/ (Gemma 4 = Apache-2.0)
Scripts/READMEs: https://github.com/Wan-Video/Wan2.2 (wan/configs/*.py) · https://github.com/Wan-Video/Wan-Animate-2 · https://github.com/meituan-longcat/LongCat-Video (README, run_demo_text_to_video.py) · https://github.com/SkyworkAI/SkyReels-V3 (README, generate_video.py) · https://github.com/Tencent-Hunyuan/HunyuanVideo-1.5 · https://huggingface.co/kandinskylab/Kandinsky-6.0-Lite-distill-5s-Diffusers · https://huggingface.co/apple/FastFrames-L · https://huggingface.co/sand-ai/MAGI-2-preview · https://huggingface.co/Vimoo-AI/Vimoo-1.0-Video · https://github.com/Vimoo-AI/Vimoo-1.0-MLX
Mac ports / third-party (3P): https://github.com/Blaizzy/mlx-video (+ PR #52) · https://github.com/dgrauet/ltx-2-mlx · https://github.com/xocialize/ltx-2-mlx-swift · https://huggingface.co/mlx-community/ltx-2.5-mlx · https://huggingface.co/zero0303/ltx-2.5-mlx-dynamic-8bit · https://huggingface.co/mlx-community/LTX-2.5-22B-Distilled-DiT-MXFP4-6bit-8bit-Calibrated · https://github.com/james-see/ltx-video-mac · https://github.com/kiarina/kiapi/blob/main/src/kiapi/capabilities/ltx2/README.md · https://modelfit.io/blog/ltx-2-5-on-mac · https://github.com/vanch007/ltx-2.5-mlx
Blogs/news (3P): https://neurocartel.com/en/blog/ltx-2-5-open-weights-4k-hdr · https://modelbrief.app/phai-a1/articles/phai-m1-overview/ · https://opensourcegen.com/blog/new-open-source-image-video-models-november-2026 · https://www.genvidkit.com/blog/wan-2-5-open-source · https://modeltrends.ai/ai-model-guides/which-wan-models-are-open-source · http://kenerateai.com/blogs/is-wan-3-0-open-source · https://hanshengchen.com/blog/pi-h3/ · https://explainx.ai/blog/lakonik-pi-h3-minimax-h3-2-step-video-dwd-november-2026 · https://neurocartel.com/en/blog/vimoo-1-0-open-video-model · https://www.llms.blog/posts/wave-forcing-open-streaming-video-wan-2-1

## 6. Gaps / not verified
- LTX-2.5 HF README is gated (could not read model card text); sizes/files from API, behaviour from the Apache-licensed GitHub repo. Guided 2.5 defaults (30 steps / CFG 3 / STG block 28) are inherited-from-2.3 inference, not an explicit 2.5 constant.
- No M3 Ultra speed number found for any model. Only M3 Max 128 GB (LTX-2.5 slow early port), M5 24 GB (streamed) and vendor GPU claims.
- Not read: MiniMax H3 step count, HunyuanVideo-1.5 main LLM encoder id, Vimoo/MagiHuman step counts, SkyReels R2V/extension step counts, SkyReels licence full text.
- Quality comparisons not attempted (no benchmark verification).
