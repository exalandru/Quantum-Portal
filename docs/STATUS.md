# Quantum Suite — status and remaining work

State as observed on 2026-12-11 morning (git, Hugging Face API, disk, the repositories' own reports). This page is the
suite-level index: decisions waiting, one paragraph per repository, the store on this machine, what blocks the next
public release, and the open findings. Details stay in each repository's plan (`<repo>/.hermes/plans/`) and in the ADRs
([adr/](adr/README.md)). Update this page when a line stops being true.

Nothing was published or pushed on 2026-12-10/11, by the owner's instruction: no Hugging Face write, no GitHub push, no
release. "Proven" below means a named test or measurement that ran; "not proven" means it did not run or does not cover it.

## Decisions waiting for the owner

| Decision | Evidence |
|---|---|
| QME HDR scope B (HDR to SDR tone-map) is not built: its decisions D3 (203-nit white, peak policy) and D8 (own tone-map pass), and the second half of D1. D9 (OS floor): the probe on macOS 14 that D9 asks for is not recorded. Scope A is implemented (see the QME paragraph below) | `QuantumMediaEncoder/build/agents/hdr/PROPOSAL.md` §8 (decisions); code: `QMECore/HDRPolicy.swift`, `HDROutput.swift`, `Pipeline.swift` |
| QME Settings window and History sheet: not built. The mockups draw no Settings content, and History needs a persisted history format that does not exist | `QuantumMediaEncoder/build/agents/n-c2/REPORT.md` |
| QME alpha in ProRes 4444 / 4444 XQ: carry it (alpha pixel format and kernels in the Metal chain) or correct the mockup ("alpha kept") | `QuantumMediaEncoder/build/agents/w1-report.md` step 5; finding A3 |
| Stylus 4B: decided 2026-12-11 (v1.5 published as is; the minors gate is met by model + input guard; GGUF yes, text only). Still to do by the release order Stylus, then apps: the Hub uploads; staged q8 in place of the local q8 for app tests. The input guard is in the QIS/QMC working trees, not committed | `$QUANTUM_DEV_DATA/QuantumPublish-staging/stylus/PUBLISH.md`, `REPORT.md` |
| Ideogram 4.6 publication (q8, q6, q4), then the app switch, then deletion of `$QUANTUM_DEV_DATA/Ideogram46` (33 GB) and of the Ideogram 4 repository; and the chained parity tolerance (3e-5 blocks, 2e-5 velocities, now in the tests) | `QuantumImageStudio/build/agents/i2m/REPORT.md` |
| Website: uncommitted changes to commit and push; H3-Image and Anima on the page (the registry lists them as user-converted, not published); a Portal page; retake three screenshots; `build-notes/` to ignore or delete before committing | `$QUANTUM_DEV_DATA/Projects/exalandru.com/build-notes/REPORT.md` |
| Delete `$QUANTUM_DEV_DATA/QIU` (13 GB): no repository reads it any more; holds the old venv and reference clones | `QuantumUpscaler/build/agents/n-g5/REPORT.md` item 1 |
| Delete `$QUANTUM_DEV_DATA/QVU` (18 GB) after looking for his own media in `clips/`, `verify/`, `jobs/` (not inspected); the goldens the tests use were copied to `$QUANTUM_DEV_DATA/QU` | same |
| Delete `$QUANTUM_DEV_DATA/QFM` (7 GB): no repository reads it any more since QIS `1be0677` (LTX goldens, VAEs and tokenizer cloned to `$QUANTUM_DEV_DATA/QIS`); what stays unread in it: the rest of `ref/LTX-2.5-Diffusers`, the IC-LoRA folder (312 MB), `backup` (96 MB) | `QuantumImageStudio/build/agents/n-c6/REPORT.md` |
| LTX upscaler in QU: which model is meant (the 1 GB latent x2 upsampler of LTX-2.5, which QIS already ports, or the IC-LoRA pixel upscaler), then a 2.5 GB download for a comparison against SeedVR2 | `QuantumUpscaler/build/agents/n-g7/LTX-UPSCALER-PROPOSAL.md` |
| Ideogram 4.6 in the registry: `QuantumPublish/docs/models.md` says "published" while the live catalogue has no `ideogram-4.6` and its repository answers 401 (private or absent): which is true | catalogue sequence 20 |
| Rewriter shared in QuantumKit: not done. App-side common code is 55 of 283 lines; the nine differences are in the two engines, which cannot link `QuantumModels` (SwiftUI). Sharing needs a Foundation-only Kit product and two calls: tokenizer load strictness / class guard, and the accepted model ids (QIS accepts `stylus-4b`, QMC does not) | `QuantumKit/build/agents/n-c7/REPORT.md` |
| Delete `$QUANTUM_DEV_DATA/QuantumStore` (36 KB): empty store left by the move | Store section below |
| Content filter (ADR 0008): false-positive corpus and threshold; FLUX.3 klein stays behind it | release blocker 1 |
| Developer ID, HF sign-in in Portal (mockup), Portal "Verify models" entry (mockup), relocation lock scope (spec amendment), QMC "does not fit in memory" warning (mockup) | findings A4, A11, A8 |
| Retire the Gemma rewriter after the apps ship with Stylus (the apps no longer require it, working trees 2026-12-11): catalogue entry `gemma-4-e4b-it`, HF repo `quantum-suite/Gemma-4-E4B-it-Quantum-MLX`, `QuantumPublish/models/gemma/`, its row in `QuantumPublish/docs/models.md` and the collection assertion in `QuantumPublish/tools/tests/test_collections.py` and `Tests/PublishCoreTests/RecipesOnDiskTests.swift`, the Portal `usedBy` fixture in `QuantumPortal/Tests/PortalCoreTests/StorageTests.swift` (lines 157-172) and the `description` strings of `Sources/PortalCore/Resources/apps.json` / `releases/apps.json`; also retire from the catalogue `ideogram-4` (after 4.6 is live), and the Real-ESRGAN entries no app requires any more | `QuantumPublish/docs/models.md` |

## Repositories

| Repository | State | Public release | Unpushed |
|---|---|---|---|
| QuantumImageStudio (QIS) | image + video, on the shared store; built-in upscaler removed (hand-off to QU); Stylus prompt format; Ideogram 4.6 port proven, not wired | v3.0.0 (2026-12-02, before the store) | 37 commits |
| QuantumUpscaler (QU) | video + image, stacked image stages, on the shared store; real-weight tests execute | none found (GitHub API answers 404 for `exalandru/Quantum-Upscaler`: private or missing) | 22 commits |
| QuantumMusicComposer (QMC) | four models on the shared store, Stylus prompt format, per-model description limits | v1.0.0 (2026-12-02, before the store) | 16 commits |
| QuantumMediaEncoder (QME) | v1 delivered; estimated time of waiting jobs; no models, no store | v1.0.0 (2026-12-02) | 8 commits |
| QuantumPortal | 1.0.0-rc.1: Apps, Models & storage, Activity, Settings, app install/update (P1–P5); `make dmg`, LICENSE and release notes draft in place | none (RC not published) | remote `exalandru/Quantum-Portal` |
| QuantumKit | `QuantumStore`, `QuantumUI`, `QuantumModels`; `StoreLocation.resolve()` | none | no remote |
| QuantumPublish | catalogue sequence 20 (25 models) | — | no remote |
| QuantumStylus | v1.5 trained and evaluated; fused BF16 + q8 local; BF16 + q8/q6/q4 staged, not published | — | no remote |

Quantum Film Maker and Quantum Image Upscaler are retired (merged into QIS and QU) and their repositories were
deleted on 2026-12-10. Full git history (`*.bundle`, restore with `git clone <file>`), their mockups and plans
(`*-hermes.tgz`) are kept in `$QUANTUM_DEV_DATA/QuantumSuite-archive/`; their model surveys moved to
[research/video-models.md](research/video-models.md) and [research/upscaler-model-landscape.md](research/upscaler-model-landscape.md).

## The store on this machine

- Every suite process resolves the store root with `StoreLocation.resolve()` (QuantumKit, `71c7d42`, `a100447`):
  `QP_STORE_ROOT`, else `~/Library/Application Support/com.exalandru.common`. Portal (`180b63d`), QMC (`1e5e3c2`), QU
  (`4b364ab`) and QIS (`b28f205`) use it; no app source names a `/Volumes` path. QU's engine test support mirrors the rule
  because the engine package has no QuantumKit dependency (`614f871`).
- Index: `~/Library/Application Support/com.exalandru.common`. Blobs: `$QUANTUM_DEV_DATA/QuantumStore-blobs`, set through the
  store's `relocateBlobs` call (the call Portal's Move Store makes; the move itself was run by a script, not from Portal's
  window). A fresh process opening the root reports that blob root.
- Installed: six models, the Quantum Upscaler set at release 3 (Real-ESRGAN general x4v3 and wdn, SeedVR2 3B q8, SeedVR2 7B
  Sharp q8, DRCT-L, VOSR 2.0), 16.6 GB. Hashes of manifests and blobs equal those of the old store; a full sha256 check of
  all 23 blobs found 0 corrupt.
- Removed to free disk, to be reinstalled from Portal: LTX-2.5, Krea 2 (and its styles), H3-Image with its text encoder,
  Anima, Real-ESRGAN x4plus. H3-Image and Anima are local conversions: reinstalling means downloading the originals (68.6 GB
  for H3-Image) and converting again.
- `$QUANTUM_DEV_DATA/QuantumStore` (the old development location) is now an empty store, 36 KB. Opened with
  `QP_STORE_ROOT` it shows no models and shares nothing with the real store. The owner can delete it.
- Portal (`62af56d`), QIS (`3cc8317`), QU (`1c88442`) and QMC (`4bb1252`) were rebuilt from these commits and installed in
  `/Applications`. QME has no store and was not rebuilt.
  - Proven: Portal's window opened on the new root and listed the six models; the installed QU `qu-cli models` read the
    new root and found the files of all six models under the blob root.
  - Not proven: the installed QIS and QMC binaries were never launched. Their store resolution was checked through the
    repository sources in debug builds (10 and 6 rows, none installed, no error).
- Release note: an app built on the current QuantumKit cannot decode a manifest without `provenance.sources[]`. Releases
  published before the re-emit (`f11a4b0`) are unreadable by it; an installed model must be at a release that carries
  `sources`. The six QU models were moved from release 2 to release 3 for this reason.
- Known Kit defect: `store.open()` removes stale `.tmp-` files in the root and in `manifests/` only
  (`ModelStore.swift:43-49`). A `.tmp-` sibling of a lease file in `leases/` is never cleaned.

## What blocks the next public release of the apps

Every app on `main` now reads the shared store; every public build predates it. A release of QIS, QU or QMC needs all
of the following.

1. **Content filter (ADR 0008)** — the image classifier does not exist. (`QuantumKit`'s `QuantumSafety` product now holds one
   thing only, Stylus's minors input guard, ADR 0008 Amendment 2; it is not this filter and does not lift this blocker.) Krea 2 Turbo and its nine styles are in the QIS
   requirements and their licence requires the filter; FLUX.3 klein too. Needs the false-positive benchmark and the
   user's threshold (Amendment 1). Unchanged.
2. **Stylus** — the apps ship with Stylus as their rewriter (done in the working trees of 2026-12-11, not committed: both
   require `stylus-4b`, `gemma-4-e4b-it` is gone from them). v1.5 measures 894/905 held-out refusals (98.8 %) and 139/141
   negatives; owner decision 2026-12-11: the gate (≥ 99 %, 0 false refusals, `QuantumStylus/docs/PLAN.md`) is met by model +
   input guard together, and the guard is integrated in both apps (ADR 0008 Amendment 2). The release is staged, not
   published (Stylus section): the apps cannot download `stylus-4b` until it is in the catalogue (Enhance shows it as not
   installed until then).
3. **Developer ID** (ADR 0005, membership renewed January 2027) — also witnesses the App Group premise of ADR 0001;
   every build is ad-hoc signed and the store is in the per-user Library.
4. **QuantumKit public** — the app packages depend on `../../../QuantumKit` by path; the public app repositories cannot
   be built by anyone else until QuantumKit is published and referenced by URL + version.
5. **Real run of the installed apps against the real store.** Not done: QIS and QMC installed builds were not launched;
   QIS has had no real-store render since the move (its models are removed); QU's chain render ran through `qu-cli`
   (below), not the app window.
6. **Manifests: release note** (store section): published releases without `provenance.sources[]` cannot be read by a new
   build. Check the live catalogue before a release.
7. **Mixed-state catalogue** (resolved 2026-12-11): Ideogram 4.6 Dev is published and in the catalogue; QIS and `apps.json` require
   `ideogram-4.6-dev`; catalogue sequence 22 dropped `ideogram-4` and its repository is deleted. A store that has Ideogram 4 installed
   keeps it (spec §3.2); the Models view lists catalogue entries only, so it shows no card for it.

## Remaining work by repository

### QIS — plan `QuantumImageStudio/.hermes/plans/2026-12-09_store-and-qfm-merge.md`
- LTX-2.5 complete and published at release 2 (q8/q6/q4, both video decoders; DiffVAE as the per-job "Quality" decoder;
  Enhance for video): `4a6d51c` in Publish, `9cc5772`, `40107bb`, `ca59b2b`, `93b9270` in QIS. LTX is not installed on this
  machine now.
- **Built-in upscaler removed** (`723596f` app, `3cc8317` engine): "Upscale in Quantum Upscaler" on image and clip tiles
  and in both Light Table panels; a popover when QU is not installed (offers Portal or download); images upscaled earlier
  still open with their tag; a queued upscale found at launch is failed with "Upscaling moved to Quantum Upscaler". The
  engine has no `upscale` command (answers `invalid`); image I/O and the resamplers moved to `Core/`.
  - Proven: 210 app tests pass against a fake launcher and a fake engine (old-record load, hand-off decision, missing file);
    `testUpscaleIsAnUnknownCommand` passes.
  - Not proven: no real launch of QU, Portal or the browser from QIS was exercised; Esc and outside-click closing are
    tested by code only. Differences from the mockup: popover width 280 pt, extra existing buttons kept.
- **Resamplers**: Lanczos and bicubic now follow Pillow's pass order (the vertical pass first when Pillow does it). 36
  fixture cases against Pillow 13.0.0 are pixel-exact (`3cc8317`). Before the fix two Lanczos cases differed (523 of
  2160 and 1110 of 4050 values). Lanczos serves the reference-image resizes of Fibo 2, FLUX.3, Qwen-Image 2.1 and
  Img2Img. Not proven: those families' real-weight tests could not run (their weights are not on the store now); other
  Pillow versions.
- **Ideogram 4.6 dev** (`4b5b0db`): the port is proven against an exact fp32 reference (the official code on CPU with
  the weights of the converted q8 model dequantized).
  - Proven: 17 parity tests executed, none skipped. Per block, fed the reference's input: ≤ 1.1e-6 relative L2 (limit
    1e-5). Embedding stage 2.1e-6, rotary tables 7.5e-6, text taps 6.4e-6, reference tokens 2.0e-6, VAE decode and encode
    1.9e-6, reference resize 0 differing pixels. Chained 34 blocks: bounds 3e-5 (blocks) and 2e-5 (velocities); worst
    measured 1.77e-5 and 1.35e-5; the excess over 1e-5 matches float32 accumulation (the reference moves by the same order
    for a half-ulp input perturbation).
  - Two port defects fixed: rotary inverse frequencies were rounded from double (now float32 like the reference), and the
    bicubic resize of reference images ran the passes in the wrong order.
  - bf16 production tests stay as noise-level guards with measured bounds (reference tokens 0.020, blocks 0.083, velocity
    0.071, sampler steps 0.083); they cannot see a defect under ~5 % per tensor.
  - Not proven: 1024 px transformer and VAE, snapback numerics, sampler steps of the edit call, q6/q4 numerics beyond one
    velocity measurement (q6 0.083, q4 0.19 against the q8 twin), one rotary frequency (index 38) that differs by one ulp
    from torch's. The Ideogram 4 precedent tests skip (weights absent), so the shared-code changes (compute-dtype
    parameter) are not re-measured against the Ideogram 4 goldens; the default path is unchanged by construction (bit-identical
    trace before the two defect fixes).
  - q8, q6 and q4 were converted locally (18.7, 14.7, 10.6 GB under `$QUANTUM_DEV_DATA/QIS/converted`). Nothing is published;
    the app still required `ideogram-4`, not 4.6, at the time; no render from a store install exists (2026-12-11: published, app switched).
- **App robustness** (`b694d10`): a cancel the engine does not honour within 10 s ends the request as cancelled and stops
  the engine (A13); at relaunch the interrupted job and the waiting jobs come back in the queue, paused, interrupted job
  first (A14); leftovers of an interrupted local conversion are removed at launch (A16). Proven against the fake engine
  and temporary stores only (210 app tests); no real engine hang, force quit or 68 GB conversion; the toast and the paused
  toolbar are not checked in a window.
- Open, report-only defects (A18): `AppModel.swift:286` `fatalError` when the library database cannot be opened (crash at
  every launch, no message); `LTXWeights.swift:54` a missing tensor in an LTX file kills the engine (job fails with a
  signal message).
- Content filter (ADR 0008): not started; required before any public release. FLUX.3 klein: unchanged (engine and footprints
  done; missing = requirements row, publication, content filter, Portal HF sign-in).
- H3-Image and Anima local conversion: complete in code, never run on real weights; the models were removed from the store.
- Tests: 63 `XCTSkip` sites remain; 33 hits of the old snapshot path `$QUANTUM_DEV_DATA/AI Models/Diffusion` (A15 open).
  LTX goldens and bench defaults still read `$QUANTUM_DEV_DATA/QFM`.
- Known gap against the mockup: the Light Table compact composer still shows the Context row.
- Candidates with an inventory, no decision: Ming-Image Design Layer, SANA-Video 2.5, MAGI-2 preview
  ([research/model-watch.md](research/model-watch.md)).

### QU — plan `QuantumUpscaler/.hermes/plans/2026-12-06_quantum-upscaler.md`
- **Real-weight tests execute.** They skipped silently before (golden folder missing, a VAE path destructured wrongly in
  `TestSupport`). `42916d3`: weights through the store, goldens under `QU_GOLDENS` (default `$QUANTUM_DEV_DATA/QU/goldens`),
  upstream checkpoints under `QU_WEIGHTS`. About 160 engine tests ran, 0 skipped, 0 failed, one class at a time: DRCT, VOSR
  (key tables, VAE, DINOv2, pipeline, fp16 production test), image stages (28), QUStages (Hone, final, media I/O, stabilise,
  DIS, ops), SeedVR2 (15 classes, 7B Sharp parity, VAE pipeline).
  The app suite: 235 tests, 0 failures.
- **No repository code reads `$QUANTUM_DEV_DATA/QIU` or `$QUANTUM_DEV_DATA/QVU`** (`git grep` finds only the format file name
  `qiu-model.json`, which is an on-disk manifest name).
- **SeedVR2 3B parity** (`1c88442`): the failure (full forward 0.35 against a bound of 0.06) was a golden defect. The golden
  had been captured with ByteDance revision e2bc8d4d; the published model is converted from 37255ff, and the two differ by up
  to 3.2 % per tensor. Golden recaptured with 37255ff weights (the old one is kept as `dit_small_3b.numz-fp16-e2bc8d4d`).
  - Proven: port in fp32 against the official code on the same q8 weights: embed ≤ 7e-7, every block ≤ 1.3e-6, final output
    1.5e-5 (exact tests, bound 1e-5 per stage, 3e-5 full forward). The recapture tool reproduces the old golden bit for bit
    with the old weights. The bf16 bounds are 1.25 × measured. 15 SeedVR2 classes pass, none skipped.
  - Not proven: the 7B golden's checkpoint is the same as the published 7B by 10 sampled tensors and a single upstream
    revision, not the whole file; the exact twin covers one clip at t = 1000.
- **Real chain render** (not the app window): `qu-cli image "Clean + texture"` (VOSR ×4 → SeedVR2 3B ×1) on a 160×112 crop:
  640×448 in 10 s cold, 2 s warm, engine peak 7.9 GB; DRCT ×4 in 1 s; a 24-frame clip through `balanced@720` (SeedVR2 3B then
  Hone) 160×112 → 1028×720 ProRes in 54 s, engine peak 15.6 GB. Frames inspected by eye: coherent, correct sizes, no colour
  shift. Limits: single tile, so tile seams are not tested; the CLI uses the app's queue and engine path but not SwiftUI; peaks
  by 1–3 s sampling can miss the true peak. **The video chain has no VOSR stage** (video presets are SeedVR2 → Hone; VOSR is
  image only); the chain was run on image frames and the clip through the video path.
- **Quit** (`6bcb479` code, witnessed through `qu-cli --quit-after`, `42916d3`): on a real render (VOSR → SeedVR2 3B, 512 px
  to 2048 px, quit in the SeedVR2 stage) the engine was gone 0.33 s after the host quit; after a SIGKILL of the host the engine
  ended 1.23 s later. Not proven: the real `AppDelegate` quit, the preview-lane stop, and the crash case with several long
  tiles (up to 120 s by design).
- Kandinsky: abandoned 2026-12-11 (owner decision; the K-VAE decode raised intermittent Metal GPU hang errors). Port removed from QU.
- LTX-2.5 spatial upscaler as a stage: proposal only (`QuantumUpscaler/build/agents/n-g7/LTX-UPSCALER-PROPOSAL.md`); nothing run.
- Not proven: Hone, DRCT and VOSR against an independent reference (their goldens are frozen files). Backlog from QIU: anime
  profile, alpha upscaling, face restoration.

### QMC — plan `QuantumMusicComposer/.hermes/plans/2026-12-09_store-and-minimax-mlx.md`
- Track A (store) done. Track B (MiniMax Music 3 in the MLX engine, replaces the upstream GGUF entry): not started.
  Candidate: Magenta RealTime 3 (out of scope for now).
- Host fixes (`c722e2b`): an unload asked during a request waits for its end and never ends it; a cancel the engine does not
  honour within 10 s ends the request as cancelled and restarts the engine. Dead symbols removed (`4bb1252`: the
  not-fit sentence, resident-VAE/DiT flags). App suite: 103 tests, 7 skipped, 0 failures at the last run reported.
- Not proven: the host fixes ran against the stub engine only; the real engine's reply to `unload` right after `done` was not
  exercised; engine test targets were only compiled that night, not run on the GPU; the installed build was not launched.

### QME — `QuantumMediaEncoder/docs/ROADMAP.md`
- Fixed (`a8a55d5`): a Copy video job cancelled before its export started aborted the app (measured: an uncaught
  AVFoundation exception); job warnings (dropped tracks, dropped alpha) are lines of the Diagnostics log. Not proven: the
  pre-macOS-15 export branch (compiled, not run); the warning lines in a window.
- Estimated time of waiting jobs (`0d8384f`): per-card estimate and header total, from the median measured speed of finished
  jobs of the same kind; no number until a job of that kind has finished. Proven: 10 unit tests, two window captures
  with seeded and real encodes. Not proven: accuracy on real-length media or across sessions.
- Settings window and History sheet: **stopped** for the owner's decision (decisions table).
- HDR, scope A (commit `5b7e937`; plan `build/agents/hdr/PROPOSAL.md`), implemented. PQ and HLG sources stay HDR:
  Copy video keeps every tag, the mastering display and content light level, and any Dolby Vision record, bit for bit (checked in
  the output file). Re-encode to ProRes 422 HQ / 4444 / 4444 XQ or HEVC 10-bit (Main10) keeps transfer, primaries and matrix,
  carries the source's mastering and light-level metadata when it has them (none is invented), writes no Dolby Vision record,
  and is verified after the write. Resize runs in linear light. 8-bit outputs (H.264, HEVC 8-bit) and HDR-to-SDR conversion
  are refused with typed messages before any file exists. Dolby Vision profiles 5 and 7 are refused on re-encode. SDR sources
  tagged BT.2020 stay refused (D4). Not built: scope B (tone-map to SDR; D3, D8).
  Gap: no 10-bit HEVC control exists in the app UI or presets (only `Recipe.bitDepth` in code or a saved recipe), so an HDR
  clip gets ProRes or Copy video in the app. The refusal message still says "Choose HEVC 10-bit or ProRes".
  Proven: `make test` in QME on 2026-12-11 (commit `82ef42a` plus the doc fixes): QMECore 204 tests and QMEApp 126 tests,
  0 failures, including the seven HDR suites (chain, copy, probe, re-encode, refusal matrix, resize, app messages). Not proven: the OS floor probe on macOS 14 (the package targets 14; measured on macOS 27.2 only).
- Alpha: ProRes 4444 / 4444 XQ drop it; the job warning names it (A3). Nothing carries alpha.
- v1 acceptance on a real week of work. v2: watch folders. Later: LUT / log / tone-map, HDR, CLI.

### Portal, Kit, Publish
- Portal: HF sign-in for gated repositories; signature pin and notarized releases once Developer ID exists; a first real
  app update through the release channel.
- Kit: `QuantumSafety` (blocker 1); the `leases/` temporary-file defect (store section).
- Publish: FLUX.3 klein, Ideogram 4.6, Stylus 4B (staged); mixed-precision q4e deferred. Published and verified on
  2026-12-10: LTX-2.5 Distilled (q8, q6, q4; release 2), Krea 2 styles, re-emitted manifests with `provenance.sources[]`
  (`f11a4b0`). Registry rows for Wan, SkyReels and MiniMax H3 video describe models no engine runs today.

### Stylus — `QuantumStylus/.hermes/HANDOFF.md`
- **4B release staged, not published**: `exalandru/Stylus-4B` (fused BF16, 16.0 GB, referenced in place) and
  `quantum-suite/Stylus-4B-Quantum-MLX` (q8 7.9 GB, q6 6.1 GB, q4 4.2 GB, text only), recipe in `QuantumPublish/models/stylus/`
  (`d6386bf`), plan in `01ef1fc`, commands in `PUBLISH.md` (never run). No Hub write was made.
- Gate: refusals 894/905 = 98.8 % against ≥ 99 %; negatives 139/141 against 0 false refusals. No waiver.
- Proven: q8, q6, q4 convert and load in mlx-lm on CPU; six fixed requests give the expected format in bf16 and in each
  quant (format only, not quality: the quant texts differ from the BF16 ones and were not judged).
- Not proven: no app loaded any of these files; q6 and q4 never ran through the Swift loader; quant quality is not
  evaluated; the staged q8 is **not bit-identical** to the local q8 used in app tests (same tensors, shapes and format; the
  scales and packed weights differ in about 1.2 % of packed words; the staged one was made on CPU, the local on GPU; cause not
  established). Draft manifests carry a placeholder commit and are not publishable.
- Decided 2026-12-11: v1.5 published as is, gate = model + input guard; the guard is integrated in QIS and QMC (working trees).
- `references/suite-facts.md` still teaches Film Maker, Video Upscaler and Image Upscaler; v1.5 answers name them. To
  correct before any further training.
- Then: publication, the apps' release, then retire the Gemma rewriter (blocker 2 above, "Retire the Gemma rewriter").

### Website — `$QUANTUM_DEV_DATA/Projects/exalandru.com`
- Updated in the working tree, not committed, not pushed: Film Maker retired (redirect `/quantum-film-maker` →
  `/quantum-image-studio`), `/quantum-video-upscaler` → `/quantum-upscaler`, Image Studio page rewritten (image + video,
  LTX-2.5, the QU hand-off; Real-ESRGAN and ×2/×4 claims removed). Tests 22/22, lint and build pass (the build logs a 404
  for the QU releases: its repository is not public). Checked in a browser at 1400 px on a local server.
- Screenshots to retake: `qis-prompts.jpg`, `qis-light.jpg`, `qis-gallery.jpg` (old status bar, built-in upscaler, no video).
- Not on the site: FLUX and Ideogram (not shipped), Portal (no page), Stylus stays "In training".

## Open findings

| # | Severity | Finding | Evidence | Direction |
|---|---|---|---|---|
| F1 | High | Four active repositories exist only on one volume, 98 % full (93 GiB free). `.hermes/` is globally git-ignored: plans, briefs, handoffs and the accepted mockups have no history at all. | `git remote -v` empty for Portal, Kit, Publish, Stylus; `df`; `~/.gitignore_global` | private remotes for the four; a tracked home for the mockups, which are the UI contract |
| F2 | High | Open-source promise not met by construction: app packages reference QuantumKit by relative path. | `Package.swift` of QIS, QU, QMC apps, Portal, Publish | publish QuantumKit, reference by URL and version (ADR 0004 mechanism) |
| F3 | High | ADR 0008 accepted, nothing implemented, models that require it already exposed on `main`. | no image-classifier code in `QuantumSafety` (it holds only the Stylus input guard) | release gate, blocker 1 |
| F4 | Medium | Engine-side shared code not extracted (ADR 0004 "Proposed"): three safetensors loaders / weight stores / quantized-linear implementations, three app-side engine hosts, the rewriter written twice (QIS `QISRewrite`, QMC `PromptRewriter`, two `StylusPrompts.swift`). Not started. | file inventory | extract the rewriter first (Stylus lands in both apps), then the engine host; model code stays per app |
| F5 | Medium | ADR 0001 (App Group container) and ADR 0005 (signed install/update) rest on premises that cannot be witnessed before Developer ID; ADR 0010 audit of QU/QMC still open (QIS done, A17). | ADR status lines | witness in January 2027; no design change expected |
| F6 | Low | Retired names in live data: Stylus suite facts (open), QuantumPublish native recipes citing `qiu-engine` (not re-checked). QU test defaults under QIU/QVU: fixed (`42916d3`). | `git grep` | sweep, one commit per repository |

### Per-app audit (2026-12-10)

One audit per app, read from the code; "state" is the situation now. Full reports: `<repo>/build/agents/audit-2026-12-10.md`
(untracked).

| # | App | Severity | Finding | State now | Direction |
|---|---|---|---|---|---|
| A1 | QIS | Medium | The store root was decided by a private copy of the old rule | **Fixed** `b28f205` (`StoreLocation.resolve()`); `git grep "$QUANTUM_DEV_DATA"` in app sources is empty in Kit, Portal, QU, QMC; QIS app sources have none | App Group when Developer ID exists |
| A2 | QU | Medium | Quit left engine processes running | **Fixed in code** `6bcb479`; witnessed on a real render through `qu-cli` (quit 0.33 s, host SIGKILL 1.23 s, single tile). Open: the GUI `AppDelegate` path; after an app crash a multi-tile image run can outlive the app until its tile ends (up to 120 s: the image server polls its parent between tiles only) | witness in the app; parent poll inside a tile |
| A3 | QME | High | ProRes 4444 / 4444 XQ drop the source alpha (measured: source `Depth=32`, output `Depth=24`, candidate `x444`) | **Warned only** (`16363d4`: named in the job warnings). The mockup still says "alpha kept". Decision pending | carry alpha, or correct the mockup |
| A4 | Portal | High (interim, known) | With `requiredTeamID == nil` any validly signed bundle installs, ad-hoc included; trust rests on the GitHub answer that gives URL, digest and size together | **Open** (`PortalCore/AppCatalogue.swift:61`, `AppInstaller.swift:206,237`) | set the constant when Developer ID exists (ADR 0005) |
| A8 | QU, QMC | Medium | ADR 0010 asks for release under memory pressure; neither app has it (QMC: idle timer and a fixed RAM rule; QU: one image stage holds all its networks) | **Open** | with the ADR 0010 audit of QIS |
| A9 | QU | Medium | Parity tests defaulted to folders that do not exist and skipped silently; image tests read `$QUANTUM_DEV_DATA/QIU` | **Fixed** `42916d3`, `614f871`. | — |
| A10 | QMC, QIS | Medium | The Enhance loader, Stylus marker and tokenizer code exist twice and have drifted (QIS accepts `stylus-4b` and loads the tokenizer strictly, QMC does neither) | **Open** (shared rewriter in Kit not started) | F4 |
| A11 | Portal | Medium | Blob relocation holds the store lock for the whole copy; "Verify models" has no UI caller | **Open** (spec amendment; mockup). Fixed earlier, `180b63d`: launch sweep of an interrupted app install, refused catalogues not shown as "Offline", single instance | spec amendment; mockup |
| A12 | QU | Low | `KandinskyMLX` is reachable from no runtime path | **Fixed**: Kandinsky abandoned, port removed | — |
| A13 | QIS | Medium | No watchdog and no cancel escalation: an engine that stops answering stalls the queue | **Fixed** `b694d10` (against the fake engine only) | — |
| A14 | QIS | Medium | At relaunch every queued job was marked failed | **Fixed** `b694d10` per the owner's decision: waiting jobs return, queue paused, interrupted job first | — |
| A15 | QIS | Medium | Real-weight image parity tests skip silently: their snapshot path no longer exists | **Fixed** `1be0677`: published weights resolve through the store, a skip names the family, the missing path and its variable, and `QIS_REQUIRE_WEIGHTS` / `make test-engine-real FAMILY=` make a missing prerequisite fail. Runnable today: Ideogram 4.6 only (17 parity tests executed in strict mode); every other family needs its model reinstalled, and the store-based paths have never run against a real QIS model | reinstall the models, run each family in strict mode |
| A16 | QIS | Medium (hypothesis) | An interrupted H3-Image or Anima install may leave originals (up to 68.6 GB) in the store's `tmp/` | **Fixed** `b694d10` (owner records and launch sweep; against the fake engine, not observed on a real conversion). The store's own GC never removes `*-convert-*` directories | — |
| A17 | QIS | Medium | ADR 0010: only H3-Image frees its transformer between requests; LTX-2.5 keeps everything resident; nothing released under memory pressure | **Open** | measure, then decide per family |
| A18 | QIS | Low | No engine outlives the app; two `fatalError` paths (library open, LTX missing tensor) | **Open**, report-only (see QIS) | — |

Fixed on 2026-12-10 and out of the table: QME cancel during verification and queue saved at the end of a job (`16363d4`);
QMC unload during a request and cancel escalation (`c722e2b`); QME Copy-video cancel crash and warnings in Diagnostics
(`a8a55d5`).

Sound, as read: QME refuses every unsupported input before writing and cleans `.part` files on cancel, failure, quit and
at the next launch; QMC's engine ends on app crash, stdin EOF and parent death; `apps.json`, its bundled copy, `SuiteApp`
and each app's requirements file agree; the store client follows the spec.

Not findings: mlx-swift 0.33.0 / mlx-swift-lm 3.33.0 / swift-transformers 1.4.0 pinned identically in every engine; macOS 14
and Swift tools 6.0 everywhere; one store format and one job contract (file maps) across QIS, QU and QMC; the Portal stays
optional; one `swift-test-guarded.sh` (physical footprint, sees Metal memory) behind every `make test`, identical in the
eight repositories.
