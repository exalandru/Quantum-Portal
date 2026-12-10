# ADR 0005 — Apps are installed and updated by the Portal from a public release channel; apps only notify

## Status
Proposed — signing/notarization premises are witnessed once the Apple Developer membership
is renewed (January 2027).

## Context

CURRENT (observed 2026-12-05):
- Apps are built locally into DMGs (`make dmg`, QVU `tools/make-dmg.sh`); no in-app updater
  (no Sparkle) in any app.
- Source repos: QIS, QVU, QMC, QME on GitHub (`exalandru/*`); QIU and QFM have no remote.
  Visibility of each repo to be confirmed; private repos cannot serve release assets to
  anonymous users.
- Version sources differ (`VERSION` file in QIU/QFM/QMC, none found in QIS/QVU/QME).
- Signing identities present today: an Apple Development certificate only; no Developer ID.

## Decision drivers
- One place to install and update the suite (user intent for the Portal).
- Apps remain usable and installable without the Portal (ADR 0001/0004 principle).
- Integrity: only binaries signed by our team are ever installed.
- No source-repo exposure required to distribute binaries.
- Future Mac App Store builds must not conflict.

## Alternatives considered
1. **Sparkle in every app** — mature, per-app autonomy; but N copies of updater config/keys,
   and the Portal would duplicate it. Rejected for V1; can be reconsidered if users run apps
   without the Portal and miss updates.
2. **Homebrew cask tap** — CLI-first, contrary to the user's GUI requirement. Rejected.
3. **Portal installs/updates from a release catalogue; apps read the same catalogue and only
   notify** — Retained.

## Decision
- **Release channel**: a public GitHub repository `exalandru/quantum-releases` holds only
  release assets (notarized, stapled `.zip` or `.dmg` per app version) and `apps.json`
  (app id, bundle id, version, min macOS, min store-client version, asset URL, sha256,
  release notes, channel `stable|beta`). Source repos may stay private.
- **Single version source per app**: a `VERSION` file, stamped into
  `CFBundleShortVersionString` at build time.
- **Portal install/update**: download → verify sha256 → verify code signature with a
  designated requirement pinned to our Team ID and notarization (`SecStaticCodeCheckValidity`)
  → quit the running app (ask the user) → atomically replace the bundle in `/Applications`
  (fallback `~/Applications` when not writable) → keep the previous version in the Trash for
  rollback → relaunch on request.
- **Apps without the Portal**: each app reads `apps.json` through `QuantumStore`'s catalogue
  client and shows "update available" with a link to the Portal (or the download page if the
  Portal is absent). Apps never replace themselves.
- **Model compatibility**: an app update whose required model release is newer than the
  installed one triggers the model update in the same Portal operation (ADR 0002 manifests).
- **App Store copies** (future) are detected by their receipt and shown as "managed by the
  App Store"; the Portal never replaces them.
- The Portal updates itself through the same channel with a small helper (V1: notify +
  download page is acceptable).

Invariants:
- **The Portal installs only bundles whose signature satisfies our pinned team requirement
  and whose sha256 matches `apps.json`.**
- **No app is required to be installed for another app to work, Portal included.**

## Amendment 2026-12-06 — releases from each app repository; interim ad-hoc integrity

Supersedes the `exalandru/quantum-releases` channel above. Observed: QIS, QVU, QME and QMC already publish
`.dmg` assets in their own public GitHub repositories, GitHub exposes a `sha256` digest per asset, and
exalandru.com reads the same `releases/latest` endpoint.
- **Release source**: each app's own repository, `releases/latest` (spec §3.4). `apps.json` keeps only
  stable facts (ids, repository, model requirements) and ships inside the Portal. No separate repository
  to maintain. Downgrade refusal replaces the catalogue sequence for app versions.
- **Interim integrity** until the Developer ID exists: sha256 = GitHub asset digest, bundle id and
  version = `apps.json` / tag, signature valid (`SecStaticCodeCheckValidity`, ad-hoc accepted). The team
  requirement is a Portal code constant (`nil` now); setting it ends ad-hoc acceptance. It is never read
  from data, and the Apple Development certificate's team (a different organisation) is never pinned.
- Reconsider a generated index (HF dataset or a JSON on exalandru.com, both derived from GitHub releases at
  build time) only if the GitHub API limit or availability becomes a measured problem.

## Consequences
- + One update UI for apps and models, coherent versions across the suite.
- − Release pipeline per app: build, sign (Developer ID), notarize, staple, upload, update
  `apps.json` — to script once in QuantumKit tooling.
- − Users who never install the Portal update manually.
- − Replacing bundles in `/Applications` needs admin rights on non-admin accounts.

## Validation
- After Developer ID is available: install/update/rollback of a real app on a clean macOS
  user account, Gatekeeper accepting the notarized bundle with no prompt beyond first launch.
- Tampered asset (bad sha256, wrong signer) is refused — automated test in the Portal.

## Open questions
- Beta channel exposure in V1 or later.
- Whether apps should migrate to Sparkle once the Portal is not the main entry point.

## References
- ADR 0001, ADR 0002, ADR 0004; `QuantumVideoUpscaler/tools/make-dmg.sh`.

## Note 2026-12-10

QFM is retired: merged into Quantum Image Studio (one app for image and video, bundle `com.exalandru.qis`, name kept). Mentions of QFM above are history and were not rewritten.
