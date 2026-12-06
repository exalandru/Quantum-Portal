# ADR 0008 — License-required content filtering runs locally, per model

## Status
Accepted; amended 2026-12-05 before any implementation (see Amendment 1).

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
