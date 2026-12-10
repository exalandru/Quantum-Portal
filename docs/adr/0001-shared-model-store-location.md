# ADR 0001 — Shared model store lives in the suite App Group container

## Status
Accepted (one premise to witness, see Validation)

## Context

CURRENT (observed 2026-12-05):

| App | Model location | Notes |
|---|---|---|
| QIS | `~/Library/Application Support/com.exalandru.qis/models` | dev: `$QUANTUM_DEV_DATA/QIS/models` (106 GB) |
| QVU | `~/Library/Application Support/com.exalandru.qvu/models` | 20 GB installed |
| QIU | `~/Library/Application Support/com.exalandru.qiu/models` | **reads QVU's directory** for SeedVR2 (hard-coded path) |
| QFM | `~/Library/Application Support/com.exalandru.qfm/models` | dev: `$QUANTUM_DEV_DATA/QFM/models` (77 GB) |
| QMC | `~/Library/Application Support/com.exalandru.qmc/models` | |

Cross-app reuse already exists (QIU → QVU) but through another app's private directory,
which breaks as soon as either app is sandboxed or QVU is uninstalled.

Constraints:
- Distribution is Developer ID + notarization first (Apple Developer renewal: January 2027);
  Mac App Store later. A sandboxed app can only reach another app's files through an
  **App Group** container it is entitled to.
- Models are large (5–60 GB each). Many users keep them on an external volume (the author does).

## Decision drivers
- One path valid for sandboxed and non-sandboxed builds (no migration when the App Store comes).
- No app owns another app's data.
- Store can live on an external volume.
- Works without the Portal installed.

## Alternatives considered

1. **`~/Library/Application Support/com.exalandru.common`** — simple, works today for
   non-sandboxed apps. Rejected: unreachable from a sandboxed app; a later App Store move
   would force a store migration and a second code path.
2. **One app (or the Portal) owns the store, others ask it via XPC** — clean ownership, but
   makes the Portal mandatory and adds an IPC surface to every model load. Rejected.
3. **App Group container `~/Library/Group Containers/<TEAMID>.com.exalandru.common/`** — same
   path sandboxed or not, every suite app signed with the group entitlement can read/write it.
   Retained.

## Decision

- The suite store root is the App Group container
  `~/Library/Group Containers/<TEAMID>.com.exalandru.common/`, obtained with
  `FileManager.containerURL(forSecurityApplicationGroupIdentifier:)`, never a hard-coded path.
- Every suite app (and the Portal) carries the entitlement
  `com.apple.security.application-groups = [<TEAMID>.com.exalandru.common]`.
- The container holds the store **metadata** (`store.json`, lock file, index) always, and the
  model **blobs** by default. The user may relocate the blobs to another volume; the
  location is recorded in `store.json` as a security-scoped bookmark (valid sandboxed or not).
- No app reads another app's container or Application Support directory. Per-app model
  directories are removed (no fallback, no migration of dev copies — dev weights are
  re-pulled from the published repos).
- Concurrency: several apps may use the store at once. Writes (install/remove/GC) take an
  advisory lock on `store.lock`; reads are lock-free because blobs are immutable (ADR 0002).

Invariant: **every model byte used by a suite app is resolved through the shared store
client; no other model path exists in shipping code.**

## Consequences
- + One location, App-Store-ready, Portal-optional.
- + QIU no longer depends on QVU being installed.
- − Requires the Team ID before the path is final; all apps must be re-signed with the group entitlement.
- − External-volume support adds bookmark handling and an "store offline" state when the volume is unmounted.
- − Dev tests that hard-code `$QUANTUM_DEV_DATA/<APP>/models` must resolve through the client
  (an env override for tests, e.g. `QUANTUM_STORE_ROOT`, is acceptable in test builds only).

## Validation
- PREMISE TO WITNESS: on macOS 15+/27, a **non-sandboxed** Developer ID app with a
  Team-ID-prefixed group entitlement accesses the group container **without** the
  "would like to access data from other apps" prompt, and a sandboxed build reaches the same
  files. Witness: two minimal signed apps, one sandboxed, read/write the same file. Until
  witnessed, the fallback is nothing — if it fails, this ADR is revisited, not patched.
- Grep gate in each app's CI: no `Application Support/com.exalandru.*/models` and no
  `$QUANTUM_DEV_DATA` in non-test sources.

## Open questions
- Team ID of the account that will notarize (the personal team vs another).

## References
- Inventory run 2026-12-05 (this conversation); `Quantum Image Upscaler/src/app/Sources/qiu-smoke/main.swift:41`.
- ADR 0002 (store layout), ADR 0004 (shared client package).

## Note 2026-12-10

QFM is retired: merged into Quantum Image Studio (one app for image and video, bundle `com.exalandru.qis`, name kept). Mentions of QFM above are history and were not rewritten.
