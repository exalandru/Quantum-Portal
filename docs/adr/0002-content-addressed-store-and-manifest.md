# ADR 0002 — Content-addressed blob store and one suite manifest format

## Status
Accepted

## Context

CURRENT (observed 2026-12-05): four manifest formats describe the same thing.

| App | File | Content |
|---|---|---|
| QIS | `qis-model.json` | `formatVersion`, `predicateVersion`, `bits`, `groupSize`, `sourceRepo@revision`, components → files (path, bytes, sha256) |
| QFM | `qfm-model.json` | same shape as QIS + `keepBF16Kinds`, `storedAt8Kinds` |
| QIU | `qiu-model.json` | `model`, `dtype`, `source{repo, revision, files}`, `files` |
| QVU | `manifest.json` | converter, mlx-swift version, source file hashes |

Byte-identical files measured across all local manifests (sha256):
- across apps: only tokenizer files (`vocab.json`, `chat_template.jinja`) — a few MB;
- inside a family: LTX-2.5 q8 and q6 share video VAE, audio VAE, spatial upscaler and
  tokenizer (~2.7 GB).

DEDUCED: with q8/q6/q4 published systematically (ADR 0003), every component kept at bf16 or
at a fixed precision across variants is shared by all three variants of that model. That is
the main dedup source; cross-app dedup happens only when two apps use the same upstream
component (e.g. a shared text encoder or VAE) — rare today, possible tomorrow.

## Decision drivers
- Each byte stored once, whatever app or variant needs it.
- Integrity: a file is either fully verified or absent.
- Safe concurrent use by several running apps.
- Removing a model never breaks another installed model.
- One format, read by one client implementation.

## Alternatives considered
1. **Directory per model/variant (today's layout)** — simple, but duplicates shared
   components and makes "is this file still needed?" a per-app question. Rejected.
2. **Hugging Face hub cache layout (`blobs/` + `snapshots/` symlinks)** — content-addressed,
   familiar, but its revision/ref model is tied to HF repos, symlinks complicate external
   volumes and sandbox bookmarks, and we would still need our own install/refcount layer.
   Rejected as the on-disk contract; HF stays the transport (ADR 0003).
3. **Own content-addressed store, files addressed by sha256, models resolved through the
   client** — Retained.

## Decision

### Layout (under the store root of ADR 0001)
```
store.json                 # store version, blob location bookmark, settings
store.lock                 # advisory write lock
manifests/<model-id>/<variant>/<release>.json   # suite manifests, as downloaded
installs.json              # which app (bundle id) requires which model-id/variant
blobs/sha256/<2 hex>/<64 hex>   # immutable files, read-only, named by content hash
tmp/                       # in-flight downloads
```

### Suite manifest (`quantum-model.json`, one per model + variant + release)
- identity: `modelId` (suite-level, e.g. `ltx-2.5`), `variant` (`q8|q6|q4`), `release`
  (monotonic), `family` (engine loader key);
- engine contract: `formatVersion`, `predicateVersion`, quantization recipe
  (`bits`, `groupSize`, per-kind overrides — today's `keepBF16Kinds`/`storedAt8Kinds`);
- `minClientVersion` (store client) and the engine format the loader must support;
- provenance: `sources[]` (every upstream repo with its commit, optional role), converter commit;
- license: SPDX id or upstream license name, license file blob, acceptance-required flag;
- `components`: name → files (`path` logical, `bytes`, `sha256`), each component tagged with
  its precision.
The per-app formats listed in Context are **removed**, not translated at load time.

### Resolution
Engines never receive a directory. The client returns a resolved model mapping each logical
path (`transformer/model-00001.safetensors`) to its blob URL. Loaders take that mapping.

### Lifecycle
- Install: download to `tmp/`, verify size + sha256, `rename` into `blobs/`, set read-only;
  write the manifest last. A manifest is present ⇒ all its blobs are present and verified.
- Requirement: an app declares the model-id/variant it needs in `installs.json`. Remove =
  drop the app's requirement; **GC** deletes manifests nobody requires, then blobs no
  remaining manifest references. GC and installs run under `store.lock`.
- Update: a new release is a new manifest; unchanged blobs are reused as is.

Invariants:
- **A blob is never modified; its name is its sha256.**
- **Every manifest present in the store is complete and verified.**
- **GC never deletes a blob referenced by a manifest that any installed app requires.**

## Consequences
- + Variant and cross-app dedup for free; updates download only changed files.
- + Truncated downloads cannot be loaded.
- − Every engine loader (QIS, QFM, QVU, QIU, QMC) must switch from "directory" to
  "resolved mapping": real migration work in each app.
- − Files are not browsable by name on disk (debugging goes through a `store` inspection
  command / the Portal).
- − Hashing large files on install costs time (single pass while downloading).

## Validation
- Store client tests: interrupted download, corrupted blob, concurrent install from two
  processes, GC with shared blobs between two variants.
- Measured dedup on the real catalogue once q8/q6/q4 are published (expected ≥ the 2.7 GB
  measured on LTX q8/q6).

## References
- Manifests under `$QUANTUM_DEV_DATA/{QIS,QFM,QIU,QVU}/models/**`.
- ADR 0001, ADR 0003, ADR 0004.

## Note 2026-12-10

QFM is retired: merged into Quantum Image Studio (one app for image and video, bundle `com.exalandru.qis`, name kept). Mentions of QFM above are history and were not rewritten.
