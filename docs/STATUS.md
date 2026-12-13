# Quantum Suite — status and remaining work

State as observed on 2026-12-13 (git, GitHub and Hugging Face APIs, and a read-only audit of every repository). This page
is the suite-level index: the release state, what blocks a stable release, the work in progress, the open findings and the
decisions waiting. Details stay in each repository's plan (`<repo>/.hermes/plans/`), in the ADRs ([adr/](adr/README.md))
and in the audit reports (`<repo>/build/agents/audit-2026-12-13.md`, untracked). Update this page when a line stops being
true.

"Proven" means a named test or measurement that ran. "As read" means the audit read the code and ran nothing.

## Release state

The suite is on release candidates and stays there until Developer ID exists (owner decision 2026-12-13).

| Repository | Public release | Remote |
|---|---|---|
| QuantumImageStudio (QIS) | `v3.1.0-rc.2` (stable `v3.0.0` predates the store) | public, pushed |
| QuantumUpscaler (QU) | `v1.1.0-rc.2` (stable `v1.0.0` shipped as Quantum Video Upscaler) | public, pushed |
| QuantumMusicComposer (QMC) | `v1.1.0-rc.2` (stable `v1.0.0` predates the store) | public, pushed |
| QuantumMediaEncoder (QME) | `v1.1.0-rc.1` (stable `v1.0.0`) | public, pushed |
| QuantumPortal | `v1.0.0-rc.2` | public, pushed |
| QuantumKit | `v1.0.0-rc.1` (local tag, not pushed) | public, pushed |
| QuantumPublish | none (tooling) | private, pushed |
| QuantumStylus | model published as Stylus 4B 1.0 | private, 2 commits not pushed |

- Model catalogue (`quantum-suite/quantum-catalog`): sequence 38, 43 models. Every model id the apps require is in it,
  except `anima` and `minimax-h3-image`, which are local conversions (ADR 0006). `wan-2.2-t2v-a14b` is in the catalogue
  and no app requires it.
- Every installed build is ad-hoc signed and not notarized.
- Quantum Film Maker and Quantum Image Upscaler are retired (merged into QIS and QU). Their git history, mockups and plans
  are in `$QUANTUM_DEV_DATA/QuantumSuite-archive/`.

## What blocks a stable release

1. **Developer ID** (ADR 0005). Membership taken on 2026-12-13; the signing and notarization path is prepared
   ([RELEASING.md](RELEASING.md)) and has never run with a Developer ID. Until then Portal installs any validly signed bundle,
   ad-hoc included (`requiredTeamID == nil`), and the apps need "Open Anyway". The App Group container is no longer part of this: deferred
   until a Mac App Store release is wanted (ADR 0001, amendment of 2026-12-13).
2. **Format stability of the model store** (lot K, in progress). As read: one unknown variant key or enum value in the
   catalogue refuses the whole catalogue; an older app shows an empty store when a newer one has written a value it does
   not know, and erases unknown fields when it rewrites `installs.json`. A build that ships with this decoder breaks at the
   first format addition.
3. **The corrections of the 2026-12-13 audit** (plan below), then rc.3.
4. **Reproducible builds**: addressed for published builds by `make release` and `QUANTUMKIT_VERSION` (lot R); QuantumKit is
   still taken by relative path, to revisit at the stable release.
5. **A real run of the released apps on a clean account**: first launch with no models, a download interrupted and resumed,
   two apps open during a download, an app update through Portal. None of this has been witnessed.

## Work in progress — plan `.hermes/plans/2026-12-13_rc3-corrections.md`

| Lot | Repository | Content | State |
|---|---|---|---|
| K | QuantumKit, store spec | tolerant decoding per entry, update-required outcome, store client gate, rewrite that preserves unknown content, free space on the blob volume, plain error messages, non-finite filter score, "test versions" off by default | done (`3a9fdb4`); proven by 291 tests and three mutations; no real full disk, second volume or two app versions side by side |
| U | QU | rotated video applied, unreadable saved jobs and tabs kept and reported, MIT texts, README | done (`f85044a`); reader proven on generated fixtures against AVFoundation, no real phone clip rendered. **Not done:** the space check before a render (the app has no size estimate for video or for scratch files) |
| I | QIS | LICENSE and notices in the app, quit confirmation for hidden results, per-row library decoding, newer-schema refusal, filter pre-flight, README | done (`51d8856`). **Open:** 9 upstream licence texts still marked `licence text to add` in `THIRD-PARTY-NOTICES.md` (ideogram4.6, lightx2v, three credit-only LTX ports, Skywork, Krea 2 Community, EVA-02) |
| M | QMC, QME | QMC: MiniMax peak 15.82 GB and pre-flight, licence text, audio assertions, tolerant settings. QME: alpha warning, tolerant queue and presets, HDR wording | done (`76591bf`, `fc141bf`). The real MiniMax serve test was compiled, not run. **Open:** a QMC library of a newer version stops the app at launch without a dialog; `presets.json` has no version field |
| P | Portal | use and lock from the store records and each installed app's own requirements file, models outside the catalogue listed, plain errors, Move Store wording, Portal update notice | done (`490398e`). Nothing seen in a running app |
| R | all | `make release` in every app (`scripts/release-guard.sh`: explicit `PRERELEASE`, committed tree, QuantumKit on the tag of `QUANTUMKIT_VERSION`); QuantumKit tagged `v1.0.0-rc.1` (local) | guard and tag done, refusals checked by hand. **Waiting for the owner:** push, rc.3 builds and publication |

None of the lots was looked at in a running app: every new sentence, alert and banner is unit-tested only.
Known flaky test: QMC `StoreUITests.testTheWarmEngineHoldsTheLeaseUntilItUnloadsOrQuits` (timing; failed once in three runs on 2026-12-13).

## Decisions

Taken on 2026-12-13:

| Subject | Decision |
|---|---|
| Channel | Release candidates until Developer ID. |
| Import of pre-store data (QU 1.0.0 under `com.exalandru.qvu`, old `models/` folders of QIS and QMC) | Not done: the apps have no users. |
| Rotated video in QU | The rotation is applied. |
| ProRes 4444 alpha in QME | For now a warning on the job card and a corrected mockup. Carrying alpha comes later. |
| "Test versions" | Follows the kind of build until the user chooses: on in a release candidate, off in a final. |
| Space check before a render in QU | After rc.3 (needs a size model per stage). |
| "Skywork Inside" mention for SkyReels | Not now. |

Waiting for the owner:

| Decision | Evidence |
|---|---|
| QME HDR scope B (HDR to SDR tone-map): D3 (203-nit white, peak policy), D8 (own tone-map pass); D9: the macOS 14 probe is not recorded | `QuantumMediaEncoder/build/agents/hdr/PROPOSAL.md` §8 |
| QME: no 10-bit HEVC control in the UI or presets, so an HDR clip gets ProRes or Copy video in the app: add the control, or keep it out | `QuantumMediaEncoder/build/agents/audit-2026-12-13.md` E2 |
| QME Settings window and History sheet: not built (no mockup content, no history format) | `QuantumMediaEncoder/build/agents/n-c2/REPORT.md` |
| Catalogue trust: TLS and a hash chain anchored in a mutable branch, no signature. Accept and document, or sign the catalogue | Kit audit K-A10 |
| MiniMax-Music3 licence §4 safeguards | QMC audit Q3 |
| LTX upscaler in QU: which model is meant, then a 2.5 GB download for a comparison | `QuantumUpscaler/build/agents/n-g7/LTX-UPSCALER-PROPOSAL.md` |
| HF sign-in in Portal for gated repositories; "Verify models" entry in Portal (mockups) | Portal audit P-A10 |
| Website: commit and push the working tree, Portal page, three screenshots to retake | `$QUANTUM_DEV_DATA/Projects/exalandru.com/build-notes/REPORT.md` |
| Delete `$QUANTUM_DEV_DATA/QuantumStore` (36 KB, empty store left by the move) | — |

## Open findings (audit of 2026-12-13, as read unless marked)

Findings that are in a lot are listed in the plan and not repeated here. Open and in no lot:

| # | Where | Severity | Finding | Direction |
|---|---|---|---|---|
| S1 | Portal | High (interim, known) | Any validly signed bundle installs; trust is the GitHub account plus SHA-256 | set the team constant with Developer ID (ADR 0005) |
| S2 | Kit | High | Blob relocation holds the store lock and the store actor for the whole copy: every other app waits with no message, no progress, no cancel. Unfinished downloads are discarded by a move | copy outside the lock, lock only for the commit; spec amendment. The Move Store confirmation says so since lot P |
| S3 | Kit | Medium | "Downloading in <App>" can stay in the other apps after the downloading app crashed or quit: nothing re-checks it without a store event | re-check on a timer while a foreign download is shown |
| S4 | Kit | Medium | Waiting for another app's blob part lock cannot be cancelled | non-blocking lock in a cancellable loop |
| S5 | Kit | Medium | No catalogue signature (decision above) | — |
| S6 | QU | Medium | Variable-frame-rate sources are retimed to a constant rate (audio drift); HDR and BT.2020 sources are decoded as Rec.709 without a message | detect, then warn or refuse |
| S7 | QU | Medium | Cmd-Q during a render gives no warning; two warm preview engines (video and image) can be resident together; an image stage holds all its networks (ADR 0010) | confirm at quit; ADR 0010 audit of QU |
| S8 | QU | Medium | Still images: transparency flattened, metadata dropped, 8-bit PNG; the README does not say so | README now (lot U), carrying later |
| S9 | QMC | Medium | No test that runs without weights checks that MiniMax output is audio; window carry beyond the second window is arithmetic-only; a 360 s song was never measured for memory | lot M adds content assertions; one measured 360 s run needs the GPU |
| S10 | QIS | Low | Live previews are not content-filtered; the engine has no upper bound on Wan size or frame count; `engine.log` is unbounded | after rc.3 |
| S11 | QIS, QU, QMC | Low | ADR 0010 (release under memory pressure) is implemented by no app; Wan and MiniMax reload every stage per clip or take | measure, then decide per family |
| S12 | Portal, Kit | Low | Two release parsers that can disagree; `ModelStore.verify()` has no UI caller; test hooks reachable by environment variable in shipped code | one parser; `#if DEBUG` |
| S13 | suite | Medium | No continuous integration in any repository: validation is the local `make test` | decide with the public release |
| S14 | suite | Low | Engine-side shared code not extracted (ADR 0004 "Proposed"): three safetensors loaders and weight stores, three engine hosts. Large files in QIS (`Store.swift` 2399 lines, `AppModel.swift` 2290, `ProtocolIO.swift` 1730, `EngineHost.swift` 1666, `Queue.swift` 1647) | after stable |
| S15 | Stylus, Publish | Low | `QuantumStylus/references/suite-facts.md` still teaches Film Maker, Video Upscaler and Image Upscaler (to correct before any further training). `QuantumPublish/docs/models.md` row "SkyReels V3 R2V: not integrated, nothing on HF" contradicts the published model; its HANDOFF says "No remote" | sweep |

Sound, as read on 2026-12-13:

- QIS content filter: no path writes a filtered image or clip to the library, a thumbnail, the clipboard, Finder or the
  Upscaler hand-off without a verdict; a missing, unreadable or failing filter holds the output; video is checked on sampled
  frames; neither the Settings switch nor a hand-edited settings file disables it for a licence-required model.
- The non-commercial upscalers, and every model under a community licence, are `click-through` in the live catalogue
  (checked against catalogue sequence 38).
- The Stylus input guard fails closed and runs before Stylus and before a custom rewriter.
- Cancel escalation, queue recovery at relaunch, engine exit on app quit or crash, and the unload race are fixed in QIS,
  QU and QMC since the audit of 2026-12-10. Wan 2.2 keeps one expert resident at a time.
- The store: every metadata write is atomic under one cross-process lock that the kernel releases on process death;
  a blob is visible only after its size and hash are checked; lease liveness survives pid reuse.
- QME: every unsupported input is refused before a file exists; the only macOS 15 API is behind an availability check.
- MLX pins are identical in every engine (mlx-swift 0.33.0, mlx-swift-lm 3.33.0, swift-transformers 1.4.0); one
  `swift-test-guarded.sh` behind every `make test`.

## Not proven anywhere

- No app update through Portal's release channel has been run end to end; the installer tests use fakes for `hdiutil`,
  the signature check and the copy.
- The cross-app store sync and a blob relocation with two real apps open.
- QIS real-weight parity for every family except Ideogram 4.6; the 1024 px Ideogram path.
- QU: rotated, variable-frame-rate and HDR sources; the GUI quit path; multi-tile crash.
- QMC: MiniMax-Music3 end-to-end audio content; memory at 360 s.
- QME: the export branch for macOS 14 (compiled, never run; measured on macOS 27.2 only).
- Stylus quants q6 and q4 through the Swift loader; quant quality.

## Per repository

### QIS
Image and video on the shared store, with LTX-2.5, Wan 2.2 (TI2V-5B, T2V-A14B, I2V-A14B with Lightning) and SkyReels V3
R2V for video; the image families are the rows of `quantum-requirements.json`. Stylus 4B is the rewriter behind the input
guard. The built-in upscaler is removed (hand-off to QU). Content filter on by default, forced for licence-required
models (ADR 0008). Plans: `QuantumImageStudio/.hermes/plans/`. Candidates with a study and no decision:
[research/model-watch.md](research/model-watch.md); MAGI-2 deferred ([VISION.md](VISION.md)).

### QU
Video and image, stacked image stages, 26 photo and anime networks beside SeedVR2, VOSR and Hone. Third-party notices are
bundled. Real-weight tests execute (about 160 engine tests, 0 skipped at the run of 2026-12-10). Backlog: alpha upscaling,
face restoration, the LTX upscaler proposal. Plan: `QuantumUpscaler/.hermes/plans/2026-12-06_quantum-upscaler.md`.

### QMC
Four model families on the shared store, MiniMax-Music3 as a native MLX port (q8/q6/q4; the GGUF runtime is removed).
Stylus 4B rewriter behind the input guard. Plan: `QuantumMusicComposer/.hermes/plans/2026-12-09_store-and-minimax-mlx.md`.

### QME
v1 delivered. HDR scope A shipped: PQ and HLG sources stay HDR through Copy video, ProRes 422 HQ / 4444 / 4444 XQ and
HEVC 10-bit, with tags and metadata carried and verified; 8-bit outputs and HDR-to-SDR are refused with typed messages.
ProRes 4444 does not carry alpha. v2: watch folders. Later: LUT, log, tone-map, CLI. Roadmap:
`QuantumMediaEncoder/docs/ROADMAP.md`.

### Portal, Kit, Publish
- Portal: Apps, Models & storage, Activity, Settings, app install and update with test versions, live store sync, model
  removal. Waiting: Developer ID (signature pin, notarization), HF sign-in for gated repositories.
- Kit: `QuantumStore`, `QuantumUI`, `QuantumModels`, `QuantumRewriting`, `QuantumSafety` (Stylus input guard),
  `QuantumUpdates`, and the sub-package `ContentFilter`. ADR 0004 still describes products that do not exist and a
  dependency "by tag": to amend with lot R.
- Publish: 43 models in the catalogue; registry `QuantumPublish/docs/models.md`, licence audit
  `QuantumPublish/docs/research/model-licenses.md`. The registry row for MiniMax H3 video describes a model no engine runs.

### Stylus
Stylus 4B 1.0 published (BF16 and GGUF on `exalandru`, MLX q8/q6/q4 on `quantum-suite`). v1 is frozen; the next major
version is in `QuantumStylus/docs/BACKLOG.md`.

### Website — `$QUANTUM_DEV_DATA/Projects/exalandru.com`
Working tree not committed on 2026-12-11 (decision above); not re-checked for this page.

## The store on this machine

Index at `~/Library/Application Support/com.exalandru.common`, blobs at `$QUANTUM_DEV_DATA/QuantumStore-blobs` (53 GB on
2026-12-13). The list of installed models was not re-read for this page. `$QUANTUM_DEV_DATA` has 251 GiB free.
