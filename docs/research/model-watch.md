# Model watch log

Suite-wide watch for new open-weight models that could enter a Quantum Suite app. One row per
triaged candidate, so a later watch only reports what changed. Verdicts: **UPDATE** (new version
of a model we ship) · **CANDIDATE** (worth an I0 inventory) · **WATCH** (waiting on something
named) · **SKIP** (reason given). Licences are read from the model card body, not the HF tag;
a candidate the user keeps goes on to an I0 inventory and the licence audit
(`QuantumPublish/docs/research/model-licenses.md`).

Last run: 2026-12-09 (since 2026-11-09)

| First seen | Model (repo) | App | Verdict | Reason / what we wait for |
|---|---|---|---|---|
| 2026-12-09 | `ideogram-ai/Ideogram-4.6-dev` (9.3B, Ideogram 4.6 Non-Commercial, gated auto) | QIS | UPDATE | already in pipeline: `QuantumImageStudio/.hermes/plans/research-ideogram46-port.md`; NC like Ideogram 4 |
| 2026-12-09 | `inclusionAI/Ming-Image-0.2-Design-Layer` (24.9B total incl. 17B MoE MLLM, MIT, 65 GB repo) | QIS | CANDIDATE — I0 done | RGBA layer decomposition; no equivalent in QIS. I0: `QuantumImageStudio/.hermes/plans/research-ming-image-layer-port.md` (MoE MLLM always in the path = large port; DiT ≈ Fibo 2 layout; MLLM + VAE shared byte-for-byte with Design) |
| 2026-12-09 | `inclusionAI/Ming-Image-0.2-Design` (6B DiT, MIT, 53 GB repo) | QIS | WATCH | design / text-rendering generator; overlaps Ideogram and Qwen-Image. Worth it only bundled with the Layer model (same stack) |
| 2026-12-09 | `sensenova/SenseNova-U1.6-8B-MoT` (17.5B, Apache-2.0) | QIS | WATCH | unified understanding + generation; no quality signal yet against current QIS models |
| 2026-12-09 | `akhaliq/MOSS-Image-IDM-2-Steps` (Apache-2.0 adapter on MOSS-Image-SFT) | QIS | WATCH | 2-step adapter for a model we ship; third-party upload, wait for an official OpenMOSS release |
| 2026-12-09 | `Efficient-Large-Model/SANA-Video_2.5` (16.9B, base Apache-2.0; audio VAE + few-step teacher = MiniMax-H3) | QFM→QIS | CANDIDATE — I0 done | T2V + sound, 10/15 s, multi-shot by prompt. Few-step checkpoint falls under the H3 licence (territory clause, card §licence) → same route as H3: user-converted (ADR 0006). I0: `QuantumImageStudio/.hermes/plans/research-sana-video-25-port.md` (~4.2 k LOC; Qwen3 TE + LTX video VAE reused; no CUDA-only path; T2V only) |
| 2026-12-09 | `IFM/PAN2` (29B, Apache-2.0, 86 GB repo) | QFM→QIS | WATCH | world model (action-conditioned video, ≤ 20 s); 29B at q8 ≈ 29 GB + encoder: fits, but it targets simulation, not creative video |
| 2026-12-09 | `kandinskylab/Kandinsky-6.0-FastGen-PDD` (MIT, gated auto) | QFM→QIS | WATCH | new distill of Kandinsky 6.0 video (already on the QFM research shortlist); card not read yet |
| 2026-12-09 | `GensPI/Vidu-S3` (Vidu S3 Community licence, 820 GB repo) | QFM→QIS | SKIP | real-time avatar / live editing, multi-GPU; 820 GB of weights |
| 2026-12-09 | `stdstu123/LynnReal-Omni-2-base` (33.1B, MiniMax-H3 licence) | QFM→QIS | SKIP | third-party H3 derivative; inherits the H3 territory clause |
| 2026-12-09 | `kandinskylab/Kandinsky-6.0-VSR-2.0-distilled2steps-Diffusers` (1.4B, MIT) | QU | UPDATE | already in pipeline: QU plan K-track (Kandinsky VSR 2.0, K2–K5) |
| 2026-12-09 | `kandinskylab/Kandinsky-ImageSR-2.0` (4.0B, MIT) | QU | UPDATE | already in pipeline: QU plan "QIU P2: Kandinsky ImageSR 2.0" |
| 2026-12-09 | `kopper/ReCaVSR` (5.3B, Wan2.2-TI2V-5B + merged LoRA; Apache-2.0 since HF commit `9c874580`) | QU | CANDIDATE — I0 done | one-step streaming 4× video SR. I0: `QuantumUpscaler/.hermes/plans/research-recavsr-port.md` (no Swift Wan port exists; ~3–3.8 k Swift lines; risk = windowed attention, CUDA-only reference) |
| 2026-12-09 | `google/magenta-realtime-3` (CC-BY-4.0, 13.7 GB repo) | QMC | CANDIDATE | live accompaniment steered by audio input; a new mode for QMC, not a replacement. Encoder-decoder LLM + SpectroStream: new port |
| 2026-12-09 | MiguMusic V1.0 (arXiv 2612.01638) | QMC | WATCH | full-song generation + rearrangement paper; no weights found on HF |
| 2026-12-09 | `google/medgemma-2-*` | Stylus | SKIP | medical variants; no Gemma 5 announced |
| 2026-12-09 | Hy3D 3.6 (Tencent) | 3D | SKIP | hosted API only, no open weights; Tencent Hunyuan 3D licences exclude the EU |
| 2026-12-09 | `wushuang98/Direct3D-V3` (MIT, 15 GB repo) | 3D | WATCH | image-to-3D, MIT; relevant once the 3D app is decided |
| 2026-12-09 | `herimor/voxtream3` (0.5B, CC-BY-NC-4.0) | TTS | WATCH | 80-language streaming TTS with 3 s voice cloning; relevant once the TTS app is decided |
| 2026-12-09 | `Zyphra/ZONOS3-Mini` (Apache-2.0, 32 GB repo) | TTS | WATCH | relevant once the TTS app is decided |
| 2026-12-09 | `sand-ai/MAGI-2-preview` (113.9B MoE, 5.9B active, Apache-2.0; audio VAE = Stable Audio Open, Stability Community) | QFM→QIS | WATCH — I0 done | fits by stage (ADR 0010): q3 resident or experts streamed from SSD (~22–25 GB). Wall = compute: one 10 s clip ≈ 7–14 h (100 steps × CFG, estimate) vs LTX-2.5 ≈ 4 min. Wait for: a measured run of the third-party MLX port `SarthakRawool/MAGI-2-preview-MLX-LowMem` when the GPU is free, and open weights of full MAGI-2 (API-only since 2026-11-24). I0: `QuantumImageStudio/.hermes/plans/research-magi2-preview-port.md` |
