# Quantum Suite — status and remaining work

State as observed on 2026-12-10 (git, Hugging Face API, GitHub API, disk). This page is the suite-level
index: one paragraph per repository, what blocks the next public release, and the open architecture
findings. Details stay in each repository's plan (`<repo>/.hermes/plans/`) and in the ADRs
([adr/](adr/README.md)). Update this page when a line stops being true.

## Repositories

| Repository | State | Public release | Unpushed |
|---|---|---|---|
| QuantumImageStudio (QIS) | image + video (QFM folded in), on the shared store, Krea styles, Stylus prompt format | v3.0.0 (2026-12-02, before the store) | 30 commits |
| QuantumUpscaler (QU) | video + image (QIU folded in), stacked image stages, on the shared store | none found (GitHub API answers 404 for `exalandru/Quantum-Upscaler`: private or missing) | 15 commits |
| QuantumMusicComposer (QMC) | four models on the shared store, Stylus prompt format, per-model description limits | v1.0.0 (2026-12-02, before the store) | 11 commits |
| QuantumMediaEncoder (QME) | v1 delivered (R1a engine, R1b app); no models, no store | v1.0.0 (2026-12-02) | 3 commits |
| QuantumPortal | 0.1.0: Apps, Models & storage, Activity, Settings, app install/update (P1–P5) | none | no remote |
| QuantumKit | `QuantumStore`, `QuantumUI`, `QuantumModels` | none | no remote |
| QuantumPublish | 23 model repositories under `quantum-suite`, catalogue sequence 19 | — | no remote |
| QuantumStylus | v1.5 trained and evaluated; fused BF16 + q8 built locally for app tests; not published | — | no remote |

Quantum Film Maker and Quantum Image Upscaler are retired (merged into QIS and QU) and their repositories were
deleted on 2026-12-10. Full git history (`*.bundle`, restore with `git clone <file>`), their mockups and plans
(`*-hermes.tgz`) are kept in `$QUANTUM_DEV_DATA/QuantumSuite-archive/`; their model surveys moved to
[research/video-models.md](research/video-models.md) and [research/upscaler-model-landscape.md](research/upscaler-model-landscape.md).

## What blocks the next public release of the apps

Every app on `main` now reads the shared store; every public build predates it. A release of QIS, QU or
QMC needs all of the following.

1. **Content filter (ADR 0008)** — no `QuantumSafety` code exists. Krea 2 Turbo and its nine styles are in
   the QIS requirements and their licence requires the filter; FLUX.3 klein too. Needs the false-positive
   benchmark and the user's threshold (Amendment 1).
2. **Stylus** — the apps ship when Stylus replaces Gemma as the rewriter. v1.5 measures 894/905 held-out
   refusals (98.8 %) and 139/141 negatives; the documented gate is ≥ 99 % and 0 false refusals
   (`QuantumStylus/docs/PLAN.md`), and no waiver is recorded. The input guard (`QuantumStylus/guard/`) is
   written but not integrated in the apps.
3. **Developer ID** (ADR 0005, membership renewed January 2027) — also witnesses the App Group premise of
   ADR 0001; today every build is ad-hoc signed and the store is in the per-user Library (ADR 0001 amendment).
4. **QuantumKit public** — the app packages depend on `../../../QuantumKit` by path; the public app
   repositories cannot be built by anyone else until QuantumKit is published and referenced by URL + version.
5. **Real store end-to-end run of QIS** (plan step A3) and the QU real chain render.

## Remaining work by repository

### QIS — plan `QuantumImageStudio/.hermes/plans/2026-12-09_store-and-qfm-merge.md`
- Done 2026-12-10: LTX-2.5 complete (q8/q6/q4 published, diffusion video decoder DiffVAE as the per-job
  "Quality" decoder, Enhance for video).
- Ideogram 4.6 dev: engine code written on CPU; left = goldens, parity, publication, app switch (Ideogram 4 then
  leaves the app, the catalogue and HF).
- Content filter (ADR 0008): not started; required before any public release.
- Planned (user, 2026-12-10): the built-in upscaler leaves QIS; its control becomes "Upscale in Quantum Upscaler"
  (three open decisions and the order: `.hermes/plans/2026-12-10_per-app-audit.md`, W8).
- Audited 2026-12-10 (A13-A18 below; report `QuantumImageStudio/build/agents/audit-2026-12-10.md`). Store root
  still the old rule (A1).
- Ideogram 4.6 goldens and parity on real weights: running (2026-12-10 evening).
- FLUX.3 klein: engine and footprints done; missing = requirements row, publication, content filter.
- H3-Image and Anima local conversion: complete in code, never run on real weights.
- FLUX.3 klein publication (gated repository) and the Portal HF sign-in that makes it installable.
- A3 real store run; H3-Image and Anima converted in the app on real weights; Krea styles render check (L4);
  Anima q4 only if a leaner protected set passes.
- Known gap against the mockup: the Light Table compact composer still shows the Context row.
- Candidates with an inventory, no decision: Ming-Image Design Layer, SANA-Video 2.5, MAGI-2 preview
  ([research/model-watch.md](research/model-watch.md)).

### QU — plan `QuantumUpscaler/.hermes/plans/2026-12-06_quantum-upscaler.md`
- Real chain render VOSR → SeedVR2 on the GPU; 7B / 7B Sharp image witness.
- Tests: 8 skipped SeedVR2 DiT parity tests and 4 Hone parity tests to re-point at store blobs; image test
  defaults still read `$QUANTUM_DEV_DATA/QIU/...` and `QIU_*` variables.
- Paused: Kandinsky VSR 2.0 (K1 GPU hang, K2–K5), Kandinsky ImageSR 2.0. Candidate: ReCaVSR.
- Backlog from QIU: anime profile, alpha upscaling, face restoration.

### QMC — plan `QuantumMusicComposer/.hermes/plans/2026-12-09_store-and-minimax-mlx.md`
- Track A (store) done. Track B (MiniMax Music 3 in the MLX engine, replaces the upstream GGUF entry) waits
  for the user's go. Candidate: Magenta RealTime 3 (out of scope for now).

### QME — `QuantumMediaEncoder/docs/ROADMAP.md`
- Fixed 2026-12-10 (`a8a55d5`): a Copy video job cancelled before its export started aborted the app; job warnings
  (dropped tracks, dropped alpha) were shown nowhere and are now lines of the Diagnostics log. To check in the
  running app: the warning lines, and single-instance behaviour.
- v1 acceptance on a real week of work. v2: watch folders. Later: LUT / log / tone-map, HDR, CLI.

### Portal, Kit, Publish
- Portal: HF sign-in for gated repositories; signature pin and notarized releases once Developer ID exists;
  a first real app update through the release channel.
- Kit: `QuantumSafety` (item 1 above).
- Publish: FLUX.3 klein, Ideogram 4.6, Stylus 4B; upload of the manifests re-emitted with
  `provenance.sources[]` if not done yet (`$QUANTUM_DEV_DATA/QuantumPublish-staging/reemit`); mixed-precision
  q4e deferred. Registry rows for Wan, SkyReels and MiniMax H3 video describe models no engine runs today.

### Stylus — `QuantumStylus/.hermes/HANDOFF.md`
- Decide: a v1.6 round for the gate, or the gate met by model + input guard together.
- `references/suite-facts.md` still teaches Film Maker, Video Upscaler and Image Upscaler; v1.5 answers
  name them. To correct before any further training.
- Then: A/B in QIS and QMC on real renders, publication (`exalandru/Stylus-4B…`), Gemma replaced in both apps.

## Open architecture findings (audit 2026-12-10)

| # | Severity | Finding | Evidence | Direction |
|---|---|---|---|---|
| F1 | High | Four active repositories exist only on one volume, 99 % full (44 GB free). `.hermes/` is globally git-ignored: plans, briefs, handoffs and the accepted mockups have no history at all. | `git remote -v` empty for Portal, Kit, Publish, Stylus; `df`; `~/.gitignore_global` | private remotes for the four; a tracked home for the mockups, which are the UI contract |
| F2 | High | Open-source promise not met by construction: app packages reference QuantumKit by relative path. | `Package.swift` of QIS, QU, QMC apps, Portal, Publish | publish QuantumKit, reference by URL and version (ADR 0004 mechanism) |
| F3 | High | ADR 0008 accepted, nothing implemented, models that require it already exposed on `main`. | no `QuantumSafety` symbol in any source | release gate, item 1 above |
| F4 | Medium | Engine-side shared code not extracted (ADR 0004 "Proposed"): three safetensors loaders / weight stores / quantized-linear implementations, three app-side engine hosts (QIS 1600 lines, QMC 627, QU `MLXServer` + `EngineProcess`), the rewriter written twice (QIS `QISRewrite`, QMC `PromptRewriter`, two `StylusPrompts.swift`). | file inventory | extract the rewriter first (Stylus lands in both apps, Stylus Studio would be a third client), then the engine host; model code stays per app |
| F5 | Medium | ADR 0001 (App Group container) and ADR 0005 (signed install/update) rest on premises that cannot be witnessed before Developer ID; ADR 0010 audit of QIS/QU still open. | ADR status lines | witness in January 2027; no design change expected |
| F6 | Low | Retired names in live code and data: QU test defaults under `$QUANTUM_DEV_DATA/QIU`, Stylus suite facts, QuantumPublish native recipes citing `qiu-engine`. | `git grep` | sweep, one commit per repository |

### Per-app audit (2026-12-10, code read; nothing was run)

Read from the code by one audit per app; "to witness" means a run is needed to observe it. Full reports:
`<repo>/build/agents/audit-2026-12-10.md` (untracked).

| # | App | Severity | Finding | Evidence | Direction |
|---|---|---|---|---|---|
| A1 | QIS | Medium | The store root is decided by `StoreLocation.resolve()` in QuantumKit (`QP_STORE_ROOT`, else `~/Library/Application Support/com.exalandru.common`; ADR 0001 amendment of 2026-12-10). The Portal, QU and QMC use it. QIS still carries its own copy of the old rule with the development path. | `git grep "$QUANTUM_DEV_DATA" -- Sources` empty in Kit, Portal, QU app, QMC app | QIS adopts the resolver after its current session; App Group when Developer ID exists |
| A2 | QU | Medium (fixed in code, to witness) | Quit now stops the running step and the preview render, and the one-shot engine exits when its parent is gone (`6bcb479`). Not yet observed on a real render. After an app crash an image run can still outlive the app until its current tile ends (up to 120 s): the image server polls its parent between tiles only. | `QU/App.swift`, `QUEngine/main.swift`, `QuitTests` | witness on the GPU: start a render, kill the app, check no `qu-engine` remains; parent poll inside a tile |
| A3 | QME | High | ProRes 4444 / 4444 XQ drop the source alpha (measured: alpha source `Depth=32`, output `Depth=24`, candidate `x444`). The engine now names it in the job warnings (`16363d4`); the mockup says "alpha kept". Carrying alpha needs an alpha-capable pixel format and alpha kernels in the Metal chain. | `QMECore/Recipe.swift:103-109`, `AlphaTests`, `build/agents/w1-report.md` | decision: carry alpha, or correct the mockup |
| A4 | Portal | High (interim, known) | With `requiredTeamID == nil` any validly signed bundle installs, ad-hoc included; trust rests on the GitHub answer that gives URL, digest and size together. No data can lower the check (a code constant). | `PortalCore/AppCatalogue.swift:61`, `AppInstaller.swift:206,237` | set the constant when Developer ID exists (ADR 0005) |
| A8 | QU, QMC | Medium | ADR 0010 asks for release under memory pressure; neither app has it (QMC: idle timer and a fixed RAM rule; QU: one image stage holds all its networks). Stages themselves are freed before the next loads. | QU report C-3, QMC report C11 | with the ADR 0010 audit of QIS |
| A9 | QU | Medium | Video parity tests default to `$QUANTUM_DEV_DATA/QU/goldens`, which does not exist (the goldens are under `$QUANTUM_DEV_DATA/QVU/goldens`): they skip silently. Image tests read `$QUANTUM_DEV_DATA/QIU` and `QIU_*`. | `Tests/SeedVR2MLXTests/TestSupport.swift:69`, `Tests/QUStagesTests/Support.swift:8` | move both folders under `$QUANTUM_DEV_DATA/QU`, rename the variables, run on the GPU |
| A10 | QMC, QIS | Medium | The Enhance loader, Stylus marker and tokenizer code exist twice and have begun to drift (QIS accepts `stylus-4b` and loads the tokenizer strictly, QMC does neither). | QMC report C13 | F4: one rewriter module in QuantumKit |
| A11 | Portal | Medium | Blob relocation holds the store lock for the whole copy (needs a spec amendment); "Verify models" has no UI caller (needs a mockup). Fixed 2026-12-10: launch sweep of an interrupted app install, refused catalogues no longer shown as "Offline", single instance. | Portal report C5, C8 | spec amendment; mockup |
| A12 | QU | Low | `KandinskyMLX` is reachable from no runtime path; the app refuses Kandinsky stages before a run (track paused). | QU report C-8 | resumes with the K-track |
| A13 | QIS | Medium | No watchdog on a request and no cancel escalation: an engine that stops answering stalls the queue (QMC had the same and is fixed, `c722e2b`). Read from code, not observed. | QIS report C2 (`build/agents/audit-2026-12-10.md`) | same mechanism as QMC |
| A14 | QIS | Medium | At relaunch every job that was queued is marked failed; none is restarted. | QIS report C3 | decision: restore the queue or keep failing them |
| A15 | QIS | Medium | Every real-weight image parity test skips silently on this machine: their default snapshot path (`$QUANTUM_DEV_DATA/AI Models/Diffusion/hub`) no longer exists. 65 `XCTSkip` sites. | QIS report C8 | defaults re-pointed at the store; a mode where a skip is a failure for GPU sessions |
| A16 | QIS | Medium (hypothesis) | An H3-Image or Anima install interrupted by a quit or crash may leave the downloaded originals (up to 68.6 GB) in the store's tmp; nothing sweeps them at launch. | QIS report C9 | settle by a run; launch sweep |
| A17 | QIS | Medium | ADR 0010 audit done: only H3-Image frees its transformer between requests; LTX-2.5 keeps everything resident; nothing is released under memory pressure. Two hypotheses to measure: warm-request peak above the published footprint, rewriter never released on the video path. | QIS report C5, C6, C10 | measure, then decide per family |
| A18 | QIS | Low | No engine outlives the app (exits on stdin EOF or parent gone, polled every 2 s). `fatalError` if the library database fails to open and on a missing LTX weight (hypotheses). | QIS report C11-C17 | — |

Fixed on 2026-12-10 and out of the table: QME cancel during verification and queue saved at the end of a job
(`16363d4`); QMC unload during a request and cancel escalation (`c722e2b`).

Sound, as read: QME refuses every unsupported input before writing and cleans `.part` files on cancel, failure,
quit and at the next launch; QMC's engine ends on app crash, stdin EOF and parent death; `apps.json`, its bundled
copy, `SuiteApp` and each app's requirements file agree; the store client follows the spec.

Not findings: mlx-swift 0.33.0 / mlx-swift-lm 3.33.0 / swift-transformers 1.4.0 pinned identically in every
engine; macOS 14 and Swift tools 6.0 everywhere; one store format and one job contract (file maps) across
QIS, QU and QMC; the Portal stays optional; one `swift-test-guarded.sh` (physical footprint, sees Metal memory)
behind every `make test`, identical in the eight repositories.
