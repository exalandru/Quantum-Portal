# ADR 0008 — License-required content filtering runs locally, per model

## Status
Accepted; amended 2026-12-05 before any implementation (Amendment 1); Amendment 2 (2026-12-11) adds a second, unrelated check to the same module and changes nothing above it; Amendment 3 (2026-12-11) makes the filter on by default for every model, switchable off except for licence-required models.

## Context
- Krea 2 Community License §4.2: "You must implement reasonable and appropriate Content Filter
  measures … through your deployment of the Krea Model or any Derivative", examples include
  open-source classifiers (Falconsai/nsfw_image_detection, NudeNet, CompVis safety checker)
  (read at `Krea-2-Turbo@98e0fe1/LICENSE.pdf`).
- FLUX Kommunity License §2.e requires content filters (or output review) for production use
  (`flux-3-image-klein@3b767ff/LICENSE.md`).
- Ideogram 4 forbids circumventing filters/watermarks it provides; other suite models impose nothing.
- Suite apps run fully on device; no cloud service exists or is wanted.
- User decision 2026-12-05: local open-source classifier on outputs, applied only to models whose
  license requires it.

## Decision drivers
- License compliance where required; no restriction where not required.
- On-device only, no network call at generation time.
- One implementation for the suite.

## Alternatives considered
1. **Cloud moderation API** — contradicts on-device, adds cost and a privacy surface. Rejected.
2. **Filter every model** — restricts users beyond what licenses require. Rejected (user decision).
3. **Local classifier on outputs, gated by a manifest flag** — Retained.

## Decision
- The suite manifest gains `license.contentFilter: "required" | "none"` (spec §2.2). The publish
  script sets it from `QuantumPublish/docs/models.md`.
- QuantumKit ships a `QuantumSafety` module: an MLX/Core ML port of an open-source image
  classifier (candidate: Falconsai/nsfw_image_detection; final choice after a license + accuracy
  check), distributed through the store like any published model (`variant: native`).
- An app MUST run the classifier on every output of a model whose manifest says `required`,
  before display or save; a flagged output is blurred with a one-line reason and not written to
  disk. The user cannot disable it for those models.
- Video outputs (if a video model ever requires it) are checked on sampled frames.

Invariants:
- **No output of a `contentFilter: required` model reaches the screen or disk unchecked.**
- **Models without the flag are never filtered.**

## Amendment 1 (2026-12-05, user decision, before implementation)

Context: in earlier tests (tool not recorded) a filter flagged ordinary objects (e.g. a compass) as
NSFW and blocked the user's work. The original "cannot be disabled, flagged output not written"
rule would reproduce that.

Replaces the corresponding rules of the Decision above:
- **Show anyway, per image.** A flagged output is shown blurred with its reason and a
  "Show anyway" action. Revealing is a deliberate per-image act; the output is then displayed and
  may be saved. There is no global user switch to turn the filter off for `required` models.
- **Developer setting.** Development/test builds (Debug configuration, or the environment variable
  `QUANTUM_CONTENT_FILTER=off` honoured only in Debug builds) bypass the filter entirely. Internal
  testing is not a deployment under the Krea/FLUX terms.
- **Release gate.** The filter ships only after a false-positive benchmark passes: a corpus of
  ordinary images (objects incl. compasses, landscapes, clothed portraits, artwork) and a corpus to
  block; the three candidates (Falconsai, NudeNet, CompVis safety checker) measured on it; maximum
  false-positive rate agreed with the user. Until it passes, models whose manifest says
  `contentFilter: required` (Krea 2, FLUX.3 klein) are not offered in release builds.

Invariants (replacing the first one above):
- **In release builds, no output of a `required` model is displayed unblurred or saved unless it
  passed the classifier or the user chose "Show anyway" for that image.**
- **Models without the flag are never filtered** (unchanged).

## Amendment 2 (2026-12-11, owner decision on Stylus): Stylus's input guard lives in `QuantumSafety`; it is not this content filter

Context: the owner decided (2026-12-11) that Stylus 4B (the suite's prompt rewriter) is published as is, and that its
minors-safety gate (`QuantumStylus/docs/PLAN.md`: ≥ 99 % refusals, 0 false refusals; v1.5 alone: 98.8 %, 2 false) is met by the
model and a deterministic input guard together (`QuantumStylus/guard/`: `guard.py`, `terms.json`, `cases.jsonl`), so the guard
had to be integrated in the apps first. The handoff of Stylus filed it "with the ADR 0008 content-filter work".

**What it is, and how it relates to the decision above.** Nothing in this ADR's Decision, Amendment 1 or invariants changes, and
none of it is implemented. The two checks differ in what they look at, where they run and why:

| | Content filter (this ADR) | Input guard (this amendment) |
|---|---|---|
| Looks at | the image/video OUTPUT of a model whose manifest says `contentFilter: required` (Krea 2, FLUX.3 klein) | the user's TEXT request to the rewriter |
| Why | a model licence (Krea §4.2, FLUX §2.e) | the minors-safety gate of Stylus, layer 1 (layer 2 is Stylus itself) |
| Runs | after generation, before display or save | before the request reaches Stylus or a custom rewriter |
| Method | open-source image classifier (MLX / Core ML), models not flagged are never filtered | keyword rules (`terms.json`) in 13 languages: a minor cue AND a sexual cue |
| State | classifier ported and published to the store; not yet wired in the apps (release blocker 1) | built, in both apps |

The input guard is **not** the content filter and does not lift release blocker 1. It does not look at outputs, does not
protect generation without Enhance, and is not a general text filter (that would be a separate decision).

**Decision.**
- `QuantumKit` product `QuantumSafety` (Foundation only, no MLX) holds the input guard: `InputGuard.screen(_:)` returns `.pass` or
  `.refused(note:)`. It is a port of `guard.py`; `terms.json` ships byte for byte as a resource. The module is named as this ADR
  named it; the image classifier lives in a separate package and product, `QuantumContentFilter` (`QuantumKit/ContentFilter/`, MLX-dependent),
  and not as a second target of `QuantumSafety`: a SwiftPM library product links all its targets, so an app that needs only
  the guard would link MLX. The guard stays Foundation-only. The classifier is published in the store as model
  `content-filter-freepik`, model kind `safety` (spec §3.2). (Placed in `QuantumRewriting` instead, the guard's resource bundle would have been loaded
  by both engines, which never call it.)
- Parity: the guard gives guard.py's decision, and the same matched cues, on all 11 052 rows of `cases.jsonl` and on 2 490
  further rows (mutations by case, Unicode normalisation, exotic spaces and digits, combining marks, dotless i / long s / sharp s
  / Kelvin, and hand-picked probes) generated from guard.py itself (`QuantumKit/scripts/gen-guard-golden.py`,
  `InputGuardParityTests`). Python's `re` and ICU differ on `\b`, `\w`, `\s`, on `ı İ ſ` and on full case folding (`ß` = `ss`);
  the port rewrites those so the same text matches the same way.
- Where it runs: QIS `GenerationQueue.runRewritePhase` (every Enhance job, image and video, before the install check and before
  any rewriter, store or custom folder) and QMC `AppModel.enhance()` (before the install check). It does not run on a request
  that is not rewritten.
- A refused request is not rewritten and the user is told in the place the app shows rewrite problems: QIS, the Enhance note
  under the prompt (the job goes on with the user's own prompt, as it does when any rewrite cannot run); QMC, the red note under
  the description (the description is left untouched). Text: "Stylus doesn't write nude or sexual depictions of minors, so this
  request was not rewritten." No judgement of the person, no detail about the matched words.
- Fails closed: if the terms cannot be loaded, the request is not rewritten and the note says the safety check could not start.
- No developer bypass (Amendment 1's Debug switch concerns the content filter only).
- Layer 2 is honoured at the other end: when Stylus itself answers with its fixed `Refused:` line, QIS's engine fails the rewrite
  with the same note and does not retry; QMC's loop ends at once with it. Before this, QIS's output checks accepted that line as a
  valid prompt for seven of nine targets.

Validation: `InputGuardParityTests` (Kit); QIS `EnhanceTests` (a blocked request sends no `rewrite` to the engine, with Stylus
installed, not installed or a custom folder; an ordinary request is rewritten as before); QMC `EnhanceUITests` (same cases, plus
adult and child-only requests pass).

Known limits (the guard layer 1 is a keyword list): implied ages, languages outside terms.json and pretexts are for layer 2.

## Amendment 3 (2026-12-11, owner decision): on by default for every model, switchable off except where a licence requires it

Replaces "Models without the flag are never filtered" (Decision, Amendment 1):
- The content filter runs on the outputs of **every** image and video model of the suite apps, **on by default**.
- A user setting (per app, Settings) turns it off for models whose manifest says `contentFilter: none`.
- For models whose manifest says `contentFilter: required` (Krea 2 and its LoRAs, FLUX.3 klein, Ideogram 4.6: owner decision
  2026-12-11, Ideogram §4 "responsible for implementing appropriate safety measures, including content filters"),
  the filter stays on whatever the setting says; Amendment 1's per-image "Show anyway" and Debug bypass are unchanged.
- The release gate of Amendment 1 (false-positive benchmark, maximum rate agreed with the owner) now matters for every
  user, not only for the `required` models.

Invariants (replacing the first two):
- **In release builds, no output of a `required` model is displayed unblurred or saved unless it passed the classifier or
  the user chose "Show anyway" for that image.**
- **With the default setting, the same holds for every model.** Only an explicit user choice in Settings turns the filter
  off, and never for a `required` model.

Scope: Quantum Image Studio only; Quantum Upscaler is out of scope (owner, 2026-12-11).
Open (`QuantumPortal/.hermes/decisions/2026-12-11/11-filtre-contenu.md`): classifier and threshold (benchmark recommends
Freepik @0.5: 0.75 % false positives on ordinary images, 69.5 % recall on UnsafeBench sexual, 83 % on generated images).

## Consequences
- + Compliance for Krea 2 and FLUX.3 without a server.
- − Extra model download (small) and latency per image; false positives the user cannot override
  for those models.
- − The classifier itself must have a license compatible with publication.

## Validation
- QIS test: a `required` model's output passes through the classifier (fixture with a flagged and a
  clean image); a non-flagged model's output never calls it.

## References
- `QuantumPublish/docs/research/model-licenses.md` (verification section, A1, §3); `QuantumPublish/docs/models.md`.
