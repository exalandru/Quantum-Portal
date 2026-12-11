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

## Amendment 2026-12-11 — the in-app update notice, and the test-version marker

Decided by the owner: Portal is an optional hub, never pushed; apps only notify.
- **Notice**: every suite app (QIS, QU, QMC, QME) shows one small "Update available · <version>" item in its status bar, no window,
  no sound. Click: Quantum Portal when installed (`com.exalandru.portal`), else the app's page on exalandru.com. Right-click: hide that
  release. The logic is QuantumKit's Foundation-only `QuantumUpdates` product; apps only draw the item.
- **Source**: the app repository's GitHub Releases, as the Portal reads them (`releases/latest`'s drafts and releases without a `.dmg`
  are ignored the same way). The apps ask the list endpoint (`releases?per_page=30`) because `releases/latest` hides pre-releases, which
  the test-version channel needs; one request holds both channels.
- **Frequency and silence**: at most one request a day (a failed one counts), in the background, never an error or a retry loop.
  Off switch: Settings in QIS and QMC, the settings popover in QU, else (QME, no settings pane) `defaults write com.exalandru.<app> quantum.updateCheck.enabled -bool NO`.
- **Test versions** (pre-releases, `rc`): ON by default in v1, user-switchable (`quantum.updateCheck.testVersions`, Settings in QIS and
  QMC). A build running `1.1.0-rc.1` is offered `1.1.0-rc.2` and `1.1.0`; with test versions off, only finals.
- **Running version**: `CFBundleShortVersionString` (`1.1.0`, always a plain triple) plus the Info.plist key **`QuantumPrerelease`**
  (`rc.1`; empty for a final), set by every build (`PRERELEASE ?= rc.1` in the Makefiles and `scripts/build-app.sh`, substituted for
  `__PRERELEASE__` next to `__BUILD__`). `CFBundleVersion` is the commit count and carries no meaning for comparison. To cut a final
  release, build with `PRERELEASE=` (empty). Comparison is semver 2.0 (`1.1.0-rc.1 < 1.1.0-rc.2 < 1.1.0`).
- **Test seams** (unset in production): `QUANTUM_UPDATE_FAKE_LATEST=<tag>` makes the check answer that tag from memory (no network, no
  stored state); `QUANTUM_FAKE_PORTAL=present|absent` overrides the Portal lookup.
- The Portal's own update logic now offers test versions too: see the next amendment.

## Amendment 2026-12-11 — channels: finals and test versions (`-rc.N`)

Owner decision. The Portal installs and updates release candidates of the suite apps.

- **Version model** (`AppVersion`): a numeric core plus an optional `-rc.N`. Order is semver: `1.1.0-rc.1 < 1.1.0-rc.2 < 1.1.0`, the RC
  number compared numerically (`rc.2 < rc.10`). Only `rc.N` is a known pre-release; any other tag (`-beta.1`, `-rc`, `-rc.x`, `+meta`) is not a
  version: it cannot be ordered, is skipped in a release list and is "not installable" when it is all there is. Displayed as `1.1.0 RC 1`.
- **Installed version**: `CFBundleShortVersionString` (`1.1.0`) plus the Info.plist key `QuantumPrerelease` (`rc.1`; absent or empty = final),
  the same key the apps and the QuantumKit update notice use. `CFBundleVersion` (integer build) plays no part. The installer checks that the
  disk image's bundle (short version + key) equals the release tag, so an RC tag whose app was built without the key is refused
  (`wrongVersion`), and refuses a downgrade by the same order (`rc.2` over `rc.1`; an RC to its final is an update).
- **Channels** (`ReleaseChannel`), chosen by the setting **Settings → Updates → Test versions**, stored in `UserDefaults`
  (`testVersions`), **ON by default for v1**:
  - ON (`includingPrereleases`): the Portal reads the release list (`releases?per_page=100`, ETag-cached, the same request as the changelog),
    skips drafts and non-version tags, and offers the **highest version** among finals and RCs (not the newest date). A final beats its own RCs.
  - OFF (`final`): `releases/latest` as before; GitHub pre-releases and `-rc.N` tags are never offered.
  - An update is offered only when the offered version is higher than the installed one, so a final user with ON is offered `1.1.0-rc.1` over `1.0.0`,
    and with OFF keeps `1.0.0`; an RC user with OFF is offered the final when it ships and never a downgrade to an older final.
    Changing the setting re-checks at once.
- **UI**: the version chip, list row, Update/Get button, notes header, quit sheet, progress lines, Activity and Changelog show `1.1.0 RC 1`; an RC
  chip is accent-coloured. Portal's own build sets `QuantumPrerelease` (`PRERELEASE ?= rc.1` in the Makefile, `__PRERELEASE__` in Info.plist) and its
  status bar reads `1.0.0 RC 1`.
- **Test seam** (scratch runs; never the owner's prefs, store or GitHub): launch arguments `--defaults-suite <name>` (cfprefsd ignores
  `CFFIXED_USER_HOME`, so preferences need their own suite), `--release-feed <dir>` (`<repo>.latest.json` and `<repo>.releases.json`; missing = 404;
  release cache in `<dir>/cache`) and `--installed-versions <file>` (`{"com.exalandru.qis":"1.1.0-rc.1"}`), with `QP_STORE_ROOT` and `QP_ACTIVITY_FILE`.
  Download URLs are still restricted to `github.com/exalandru/<repo>/releases/download/`.
- Not changed: Portal does not update itself.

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
- Whether the default of Test versions becomes OFF after v1 (it is ON for v1 by owner decision).
- Whether apps should migrate to Sparkle once the Portal is not the main entry point.

## References
- ADR 0001, ADR 0002, ADR 0004; `QuantumVideoUpscaler/tools/make-dmg.sh`.

## Note 2026-12-10

QFM is retired: merged into Quantum Image Studio (one app for image and video, bundle `com.exalandru.qis`, name kept). Mentions of QFM above are history and were not rewritten.
