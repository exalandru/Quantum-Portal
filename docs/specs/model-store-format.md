# Model store format — specification v1

Status: Draft for review · Implements ADR 0001, 0002, 0003, 0006 · Owner: QuantumKit `QuantumStore`

This document is normative: the store client, the publish pipeline and the Portal follow it.
Keywords MUST / MUST NOT / SHOULD are used in their RFC 2119 sense.

---

## 1. Terms

| Term | Meaning |
|---|---|
| **Model** | A suite-level model identity, e.g. `ltx-2.5`, independent of precision. |
| **Variant** | A precision of a model: `q8`, `q6`, `q4`, or `native` for models never quantized (DRCT-L, Hone). |
| **Release** | Integer ≥ 1, per model, incremented whenever any byte, recipe or engine format of any variant changes. All variants of a release are published together. |
| **Component** | A named group of files the engine loads together (`transformer`, `text_encoder`, `vae`, `tokenizer`, …). |
| **Logical path** | The path the engine asks for, e.g. `vae/diffusion_pytorch_model.safetensors`. |
| **Blob** | An immutable file in the store, named by its sha256. |
| **Origin** | `published` (we host it, ADR 0003), `local-conversion` (converted on the user's Mac, ADR 0006), `upstream` (downloaded as is from its publisher, e.g. MiniMax Music 3 GGUF). |
| **Manifest** | `quantum-model.json`: the complete description of one model + variant + release. |
| **Catalogue** | `catalog.json`: the list of every model, variant and current release the suite knows. |

Identifiers:
- `modelId`: `^[a-z0-9][a-z0-9.-]{1,63}$` (e.g. `qwen-image-2.1`, `seedvr2-7b`).
- Logical paths: relative, `/`-separated, no `.` or `..` segments, no leading `/`, case-sensitive,
  unique within a manifest, UTF-8 NFC.
- Hashes: lowercase hex sha256 of the file bytes.

---

## 2. Manifest — `quantum-model.json`

### 2.1 Schema

```json
{
  "schema": "quantum-model/1",
  "modelId": "ltx-2.5",
  "displayName": "LTX-2.5",
  "variant": "q6",
  "release": 3,
  "origin": "published",

  "engine": { "family": "ltx25", "formatVersion": 1, "predicateVersion": 1 },

  "quantization": {
    "recipe": "ltx25-r2",
    "bits": 6,
    "groupSize": 64,
    "componentPrecision": { "transformer": "q6", "text_encoder": "q8", "video_vae": "bf16",
                            "audio_vae": "bf16", "upscaler": "bf16", "tokenizer": "none" },
    "keepBF16": ["connectors", "text_encoder:self_attn.o_proj"]
  },

  "provenance": {
    "sources": [
      { "repo": "Lightricks/LTX-2.5", "revision": "69ecadd4932572caf956135d41cbcdbd697aa442",
        "role": "transformer, text_encoder, video_vae, audio_vae, upscaler" },
      { "repo": "Lightricks/LTX-2.5-Diffusers", "revision": "6c8059af7e66620e0c6bab3237cd591e2fdf61b7",
        "role": "tokenizer" }
    ],
    "converter": { "repo": "exalandru/Quantum-Film-Maker", "commit": "<sha>" },
    "createdAt": "2026-12-20T10:00:00Z"
  },

  "license": {
    "id": "ltx-2-community",
    "name": "LTX-2 Community License",
    "file": "LICENSE",
    "notice": "NOTICE",
    "acceptance": "click-through",
    "restrictions": ["revenue-threshold"],
    "label": null,
    "contentFilter": "none"
  },

  "source": { "repo": "quantum-suite/LTX-2.5-Quantum-MLX", "revision": "<commit sha>" },

  "requires": { "storeClient": 1, "recommendedMemoryGB": 64 },

  "components": {
    "transformer": {
      "precision": "q6",
      "files": [
        { "path": "transformer/model-00001.safetensors", "remote": "q6/transformer/model-00001.safetensors",
          "bytes": 4294967296, "sha256": "…" }
      ]
    },
    "video_vae": {
      "precision": "bf16",
      "files": [
        { "path": "video_vae/ltx-2.5-video-vae-conv-bf16.safetensors",
          "remote": "common/video_vae/ltx-2.5-video-vae-conv-bf16.safetensors",
          "bytes": 1476395008, "sha256": "685b06ee3d9b…" }
      ]
    }
  },

  "files": {
    "LICENSE": { "remote": "LICENSE", "bytes": 21000, "sha256": "…" },
    "NOTICE":  { "remote": "NOTICE",  "bytes": 900,   "sha256": "…" }
  },

  "totalBytes": 37400000000
}
```

### 2.2 Field rules

- `schema` is `quantum-model/<major>` or `quantum-model/<major>.<minor>` (§2.4). A client reads `quantum-model/1` and any
  `quantum-model/1.<minor>`, and MUST ignore unknown fields (additive evolution within `/1`). A higher **major** is "update
  required" (§2.4), never "corrupt".
- `requires.storeClient` is the version of the store client protocol the manifest needs (an integer; the QuantumKit constant
  `StoreClient.version` is the one a build speaks, today `1`). A client whose version is LOWER than `requires.storeClient`
  MUST NOT install and MUST NOT resolve that manifest: the outcome is "update required" for that model only, reported before
  any blob is fetched. Other models are unaffected. A publisher raises it only when an older client would misread the model
  (a new component layout, a new blob addressing), never for an additive field.
- `engine.family` / `formatVersion` / `predicateVersion` are the engine's contract (today's
  QIS/QFM fields, unchanged meaning). An app MUST refuse a manifest whose `formatVersion` its
  engine does not support and report "app update required".
- `quantization` is absent for `variant: "native"`. `componentPrecision` values:
  `q8|q6|q4|bf16|fp16|fp32|none`. `keepBF16` carries today's QFM `keepBF16Kinds` verbatim;
  QFM `storedAt8Kinds` becomes `componentPrecision` entries.
- `license.acceptance`: `none` | `click-through`. `restrictions` (free list, rendered by the UI):
  `research-only`, `non-commercial`, `revenue-threshold`, `territory`, `attribution`.
  `label` is the short text shown on the model (e.g. `"Research / evaluation only"`).
- `source` is present for `published` and `upstream` origins and MUST pin a **commit sha**,
  never a branch. Download URL of a file:
  `https://huggingface.co/{source.repo}/resolve/{source.revision}/{remote}`.
- `license.contentFilter`: `required` | `none` (ADR 0008). When `required`, every output of the
  model MUST pass the suite classifier before display or save.
- `provenance.sources` is a **non-empty** array naming EVERY upstream repository the model's bytes
  come from, each pinned to a commit: `{ "repo": string, "revision": string, "role"?: string }`.
  `revision` MUST be a 40-character lowercase hex commit sha (never a branch); `role` is free text
  for the UI and the NOTICE (`"transformer"`, `"style: retroanime"`). Two entries MUST NOT repeat the
  same `(repo, revision)` pair (the same repo at two revisions is allowed). A model built from one
  repo has a one-element array. Order is the publisher's; the first entry is the model's main
  source. The former `sourceRepo` / `sourceRevision` keys are removed: a manifest that has them
  instead of `sources` is invalid (no alias, no fallback decoding). `provenance.converter` and
  `provenance.createdAt` are unchanged.
- For `local-conversion`, `source` is absent and `provenance` names the upstream repos/revisions
  (`sources`) and the local converter version. Converted files have no `remote`. A component taken from a
  **published** model (ADR 0006) instead carries `"from": {"modelId", "variant", "release"}`
  and the same `path`, `bytes`, `sha256` as in that model's manifest, **without `remote`**. Installing
  such a model first installs the referenced published model+variant (which records its own
  requirement); its blobs are shared, never re-downloaded.
- `files` holds non-component files (license texts). Every logical path, component or not,
  appears exactly once across `components.*.files[].path` and `files` keys.
- `totalBytes` = sum of all `bytes`. It is the **download** size before dedup.

### 2.3 Canonical form and identity

The manifest is serialized as canonical JSON: UTF-8, keys sorted, no insignificant whitespace,
integers without exponent, no trailing newline. Its identity is `manifestSha256 = sha256(canonical bytes)`.
The catalogue references manifests by this hash; the store keeps the canonical bytes.
A client MUST check that fetched manifest and catalogue bytes are already canonical
(parse → canonical re-encode → byte-equal) and refuse them otherwise. This rejects duplicate keys
(JSON parsers silently keep one), non-integer or exponent numbers (`1e3`), and any whitespace, so
the bytes a hash pins are exactly the bytes the client interprets.

### 2.4 Schema identifiers, major and minor

Every store document carries `schema`: `<name>/<major>` or `<name>/<major>.<minor>`, both numbers decimal digits only
(`quantum-catalog/1`, `quantum-catalog/1.1`). This holds for the manifest, the catalogue, `store.json`, `installs.json`,
download records and lease files (not for `quantum-requirements/1` and `apps.json`, which keep an exact identifier).

- Same name and same major, any minor (or none): the client reads it. A minor adds fields and values; it never changes the
  meaning of a field a major-`N` client knows.
- Same name, **higher** major: the outcome is a typed *update required*, distinct from "corrupt" (the bytes are fine) and from
  "offline" (the network is fine). The client shows "update the app", changes nothing on disk and, for a document the store
  shares, refuses the operation that needed it.
- A lower major, another name or an unparseable version: unsupported (refused as before).

### 2.5 Tolerance: what a reader does with what it does not know

A writer on a newer minor may add fields, enum values, variant keys and whole entries. A reader MUST never turn that into a
guess:

- **Unknown fields** are ignored when reading. A client that REWRITES `installs.json` or `store.json` keeps them (§4.1, §4.2).
- **Catalogue entries** are read one at a time. An entry the client cannot fully understand is *skipped*, alone, and counted;
  the rest of the catalogue is used. "Cannot fully understand" is: an unknown `origin`, `license.acceptance` or other enum value
  the client needs, a missing required field, a field of the wrong type, or no known variant left (see below). The client MUST
  NOT substitute a default for a value it does not know: an unknown `acceptance` is never read as `none`. The number of skipped
  entries is shown to the user ("N models need a newer version of <app>.").
- **Variant keys** that are not `q8`, `q6`, `q4`, `native` are left out of their entry (not shown, not installable). An entry
  with no known variant left is skipped. A *writer* (the publish pipeline) MUST still refuse a key outside that set.
- The rules of §1 (model id, unique ids) and the canonical-bytes rule (§2.3) are not tolerance: a catalogue that breaks them is
  refused as a whole.

---

## 3. Catalogue — `catalog.json`

Hosted in the HF dataset repo `quantum-suite/quantum-catalog` (ADR 0009), file `catalog.json`, fetched at a
pinned branch head (`main`) and **verified by sequence** (see 3.2).

### 3.1 Schema

```json
{
  "schema": "quantum-catalog/1",
  "sequence": 42,
  "generatedAt": "2026-12-20T10:05:00Z",
  "models": [
    {
      "modelId": "ltx-2.5",
      "displayName": "LTX-2.5",
      "origin": "published",
      "kind": "video",
      "license": { "id": "ltx-2-community", "name": "LTX-2 Community License",
                   "acceptance": "click-through", "label": null },
      "release": 3,
      "variants": {
        "q8": { "manifest": { "repo": "quantum-suite/LTX-2.5-Quantum-MLX", "revision": "<sha>",
                              "path": "q8/quantum-model.json", "sha256": "…", "bytes": 9000 },
                "totalBytes": 41000000000 },
        "q6": { "…": "…" },
        "q4": { "…": "…" }
      }
    },
    {
      "modelId": "minimax-h3-image",
      "displayName": "MiniMax H3-Image",
      "origin": "local-conversion",
      "kind": "image",
      "license": { "id": "minimax-community", "acceptance": "click-through",
                   "restrictions": ["territory"], "label": "Not licensed in the EU, UK, KR, US" },
      "upstream": { "repo": "MiniMaxAI/MiniMax-H3-Image", "revision": "8ced6006…" },
      "variants": { "q8": { "estimatedBytes": 61000000000 }, "q6": {}, "q4": {} }
    },
    {
      "modelId": "minimax-music3-gguf",
      "displayName": "MiniMax Music 3 (GGUF)",
      "origin": "upstream",
      "kind": "music",
      "category": "music",
      "license": { "id": "minimax-music3-community", "name": "MiniMax-Music3 Community License",
                   "acceptance": "click-through", "restrictions": ["attribution", "revenue-threshold"], "label": null },
      "release": 1,
      "upstream": { "repo": "Serveurperso/MiniMax-Music3-GGUF", "revision": "d4f7a6402a4ca10c8b3ca2f648c8a46c103558bc" },
      "variants": {
        "native": { "manifest": { "repo": "quantum-suite/quantum-catalog", "repoType": "dataset",
                                  "revision": "<dataset commit>",
                                  "path": "manifests/minimax-music3-gguf/native/quantum-model.json",
                                  "sha256": "…", "bytes": 9000 },
                    "totalBytes": 12822954573 }
      }
    }
  ]
}
```

### 3.2 Rules

- `sequence` is strictly increasing. The client stores the highest sequence seen in `store.json`
  and MUST refuse a catalogue with a lower sequence (rollback protection).
- A model that is absent from a newer catalogue is **withdrawn** (the sequence still increases by one; there is no other marker).
  Nothing installed is touched: installed manifests and blobs stay, `resolve` works offline from them, and GC removes them only when
  no requirement names them (§5.3). The client can no longer install or update that model (a requirement whose model the catalogue
  lacks is reported as not in the catalogue). A client that lists models from the catalogue has no entry for it.
- `category` (optional, additive within `/1`): what the model does, for browsing. Values:
  `image` (image generation), `video` (video generation), `upscaling` (image and video upscaling and
  restoration), `music` (music and audio generation), `language` (language models), `text-encoder`
  (text encoders used by other models). Absent or unknown → the client shows it under "Other"; a client
  never refuses a catalogue for it. The publish recipe is the source of the value.
- `kind` (additive within `/1`; optional for readers, required for every new publication): the section a model is
  listed under in browsing UIs (Quantum Portal's Models view). Values:
  `video` (video generation), `image` (image generation), `upscaler` (image and video upscaling and restoration),
  `music` (music and audio generation), `text` (text encoders and prompt rewriters used by other models; the
  model's card says which models need it, derived from the apps' requirements, not stored here), `safety` (safety
  classifiers an app runs over its own input or output, e.g. the content filter Quantum Image Studio uses to blur
  generated images; listed last, in a "Safety" section; added 2026-12-11 as a new value of the same field, so
  readers that predate it keep it as an unknown kind and show it under "Other"). A reader decodes
  a catalogue without `kind` (older catalogues, e.g. sequence 24 and before) and keeps an unknown value as written;
  an entry with no `kind` or an unknown one is listed under an "Other" section, shown only when at least one such
  entry exists. A reader never refuses a catalogue for it. The publish recipe (`kind`, required, one of the six
  values) is the source of the value; the publish script refuses a recipe or a new catalogue entry without a valid
  `kind`. Unlike `category` (finer, optional, legacy), `kind` is the single field the apps and Portal group on.
- `manifest.repoType` (optional, additive within `/1`): the kind of Hugging Face repo that hosts the
  manifest. `"model"` (the default when absent) → `https://huggingface.co/{repo}/resolve/{revision}/{path}`;
  `"dataset"` → `https://huggingface.co/datasets/{repo}/resolve/{revision}/{path}`. A writer omits the field
  for `"model"`, so existing catalogue bytes do not change. A client MUST refuse an unknown `repoType` for
  that variant only (the rest of the catalogue stays usable). It applies to the manifest only; blob
  downloads keep using `source` (§2.2).
- The catalogue contains **distribution facts only**. Engine capabilities (samplers, sizes,
  steps…) stay in each app, versioned with its engine.
- A model listed with `origin: local-conversion` carries no manifest; the owning app's
  converter produces a manifest locally (ADR 0006).
- An `origin: upstream` model's manifest is hosted in the catalogue dataset `quantum-suite/quantum-catalog`
  at `manifests/<modelId>/<variant>/quantum-model.json` (D14). The catalogue references it like any
  published manifest (`repo` = `quantum-suite/quantum-catalog`, `repoType` = `"dataset"`, `revision` = the dataset
  commit that holds the file, `path`, `sha256`, `bytes`; without `repoType` the client would ask the model-repo
  URL, which does not exist). Blobs are not re-hosted: each file's `remote` is a path inside
  `source` (the publisher's repo pinned to a commit, §2.2), and downloads use that URL. The publish script
  writes the manifest (`quantum-publish manifest --origin upstream`). Upload order: the manifest commit
  first, then the catalogue whose entry names that commit.
- The publish script is the only writer. It refuses a model whose license audit row is not
  "publish allowed" (ADR 0003 invariant).

### 3.3 App requirements

Each app embeds its requirements (bundle resource `quantum-requirements.json`):

```json
{ "schema": "quantum-requirements/1",
  "models": [ { "modelId": "ltx-2.5", "minRelease": 3, "defaultVariant": "q6", "optional": false } ] }
```

Optional presentation fields per model, read only by the in-app Models sheet (QuantumKit):
`section` (string, the heading the row is listed under, e.g. `"SeedVR2"`), `sectionHint` (one line under that
heading) and `group` (string: requirements sharing a `group` are shown as one row with that name, e.g. `"Hone 1.0"`
for `realesr-general-x4v3` + `realesr-general-wdn-x4v3`; a group is installed when all its models are), `role` (one
line under the row name). Absent = one row per model under a default section (required / optional).

`apps.json` (ADR 0005) copies these requirements for apps that are not installed yet.

### 3.4 App catalogue — `apps.json` and GitHub releases

**`apps.json`** (`quantum-apps/1`) holds only the stable facts of each suite app. It is authored in the
Quantum Portal repository (`releases/apps.json`) and bundled in the Portal; it changes when an app joins
the suite or changes its model needs, with a Portal release.

```json
{ "schema": "quantum-apps/1",
  "sequence": 1,
  "generatedAt": "2026-12-06T10:00:00Z",
  "apps": [
    { "appId": "qu", "bundleId": "com.exalandru.qu", "displayName": "Quantum Upscaler",
      "summary": "Low-resolution footage and stills, rebuilt at high resolution.",
      "description": "SeedVR2 and Hone for video, tuned shot by shot. …",
      "website": "https://www.exalandru.com/quantum-upscaler", "githubRepo": "Quantum-Upscaler",
      "requirements": [ { "modelId": "seedvr2-3b", "minRelease": 1, "defaultVariant": "q8", "optional": true } ] } ] }
```

- `appId`: `[a-z0-9-]+`, unique; `bundleId` unique; `githubRepo`: `[A-Za-z0-9._-]+`, unique, a repository
  of the GitHub owner `exalandru` (the owner is a Portal constant, never data).
- `requirements`: same objects as `quantum-requirements/1` `models`.
- `summary` (one line) and `description` (a short paragraph) say what the app does; the copy comes from
  exalandru.com (`src/content/products.ts`, `line` / `body`). `website` MUST start with
  `https://www.exalandru.com/`.

**Releases** come from each app's own repository, the same source exalandru.com uses:
`GET https://api.github.com/repos/exalandru/<githubRepo>/releases/latest` (conditional with `ETag`;
no token). With **Test versions** on (default in v1) it reads the list `…/releases?per_page=100` instead and takes the highest version
among finals and `-rc.N` pre-releases (ADR 0005, amendment "channels"). The Portal reads `tag_name` (leading `v` stripped, dotted numeric
version with an optional `-rc.N` required), `draft` (true → ignored) and `prerelease` (true → ignored unless Test versions is on), and picks the asset whose `name` ends in `.dmg`
(an `arm64` name first if several). The asset MUST carry a GitHub `digest` of the form `sha256:<64 hex>`
and its `browser_download_url` MUST start with
`https://github.com/exalandru/<githubRepo>/releases/download/`; otherwise the release is shown as
"not installable". 404 → the app has no release yet (it can still be detected and opened).
The full changelog is `GET …/repos/exalandru/<githubRepo>/releases?per_page=100` (drafts skipped,
pre-releases marked), each release's `body` rendered as GitHub-flavoured Markdown.

Install of a release:
1. Download the `.dmg` (resumable, into the Portal's staging directory), check `size` and the sha256 digest.
2. `hdiutil attach -nobrowse -readonly -noautoopen -noverify` to a private mount point (`-noverify`: the sha256 of
   step 1 already covers the image); exactly one `.app` at the
   image root, else refuse.
3. Its `CFBundleIdentifier` equals `bundleId`, `CFBundleShortVersionString` equals the tag version, and its
   code signature is valid (`SecStaticCodeCheckValidity`). The Team-ID requirement is a Portal code
   constant, `nil` until the suite has a Developer ID (ADR 0005, Interim); never a field of any data.
4. A version lower than the installed one is refused (downgrade protection replaces the sequence rule for
   app releases).
5. Copy the bundle to staging on the target volume and detach the image. If the app is running, ask the
   user to quit it. Replace by renames on the same volume: old bundle → staging backup, new bundle → its
   path; any failure renames the backup back. The backup goes to the Trash only once the new bundle is in
   place.

---

## 4. Store layout

Root = `StoreLocation.resolve()` (QuantumKit): `QP_STORE_ROOT` when set, else
`~/Library/Application Support/com.exalandru.common` until the apps are signed; the App Group container
`<TEAMID>.com.exalandru.common` afterwards (ADR 0001 and its amendment of 2026-12-10).

```
store.json
store.lock
installs.json
manifests/<modelId>/<variant>/<release>.json      canonical manifest bytes
blobs/sha256/<hh>/<64 hex>                         mode 0444, immutable
leases/<pid>-<bundleId>.json                       models in use by a running process
downloads/<pid>-<bundleId>-<modelId>-<variant>.json  in-progress download of a live process (§4.4)
downloads/paused-<bundleId>.json                   downloads the app paused at Quit; read once on its next launch (§4.4)
tmp/<sha256>.part (+ <sha256>.part.lock)           in-flight downloads, resumable, one per blob digest
tmp/<uuid>.part                                    writers of local conversions and of blob relocation
```

If the user relocated the blobs (ADR 0001), `blobs/` and `tmp/` live under the relocated root;
metadata always stays in the container. `tmp/` MUST be on the same volume as `blobs/`
(atomic `rename`).

### 4.1 `store.json`

```json
{ "schema": "quantum-store/1", "blobRootBookmark": null, "lastCatalogSequence": 42,
  "lastCatalogSha256": "…", "createdAt": "…", "minClient": 1 }
```

`minClient` (optional integer, additive within `/1`) is the lowest store client version (`requires.storeClient`, §2.2) allowed
to use this store. A newer client sets it when it has changed the store in a way an older client would damage. A client whose
version is LOWER than `minClient`, or that meets a `store.json` of a higher schema major, MUST refuse every operation of the
store (open, read, install, resolve, GC) with "update required", before it reads or writes anything else, and MUST NOT
modify `store.json`. It is re-read on every operation, so an update by another app takes effect without a restart.

A client that rewrites `store.json` (a catalogue accepted, a relocation) changes only the fields it owns and carries every
other field over unchanged, `minClient` included.

The last accepted catalogue bytes are cached at `catalog.json` in the store root (offline use).
A fetched catalogue with `sequence` lower than `lastCatalogSequence` is refused; with an equal
sequence it is accepted only if its sha256 equals `lastCatalogSha256` (same sequence, different
bytes = publisher error or tampering).

### 4.3 Relocating the blobs

Under the lock: copy every blob to `<new>/blobs/…` and verify each copy (size + sha256); write
`store.json` with the new `blobRootBookmark` and `oldBlobRootBookmark` = the previous location
(atomic, the commit point; the string `"root"` when the previous location is the store root itself;
`blobRootBookmark` absent/`null` means the blobs live in the store root); then delete the old `blobs/` and
`tmp/` and write `store.json` again without `oldBlobRootBookmark`. A crash before the commit leaves the
old store intact (the partial copy is removed on retry); after it, the next open finishes the
deletion recorded in `oldBlobRootBookmark`. If the bookmark
cannot be resolved (volume unmounted, folder deleted), every operation that needs blobs fails with a
typed "store offline" error naming the volume; metadata stays readable. A bookmark follows a rename
or move of the folder within its volume (measured 2026-12-05): the store follows it and refreshes
the bookmark. Relocation is refused while any running process holds a lease (install in flight or
resolved model), since apps may open blob URLs lazily.

### 4.4 Change propagation, in-progress downloads, paused downloads

**Change propagation.** After every mutation others can see (`installs.json`, garbage collection, blob relocation,
the start and end of a download) the writer — always `ModelStore` — posts `com.exalandru.common.storeChanged` on the
`DistributedNotificationCenter` (`object` = the store root path with symlinks resolved; `userInfo.pid`), and on the local
`NotificationCenter` (`userInfo.root`). Every reader (`StoreChanges.observe(root:)`) listens to both AND watches the store
root and `downloads/` with `DispatchSource` file-system objects, so an older writer that never posts, a dropped
notification or a sandbox is covered: the atomic replace of `installs.json` changes the directory. Events are coalesced
(300 ms debounce): a burst calls the handler once, on the main actor. Apps reload their rows in it (`AppModels`
does so itself once `start()` ran; the Portal likewise); caches an app keeps beyond the rows refresh in
`AppModels.onExternalChange`. A notification carries no state: the reader re-reads the files.

**In-progress download record** (`downloads/`, one file per process, model and variant):

```json
{ "schema": "quantum-download/1", "pid": 4242, "processStart": "1764930000.123456", "bundleId": "com.exalandru.qis",
  "modelId": "qwen-image-2.1", "variant": "q6", "bytesDone": 123456789, "bytesTotal": 9876543210,
  "startedAt": "2026-12-11T20:00:00Z" }
```

- Written by `ModelStore.install` before the first blob download, under the store lock, only when a blob is missing; removed
  when the install ends however it ends. `bytesDone` is rewritten at most every 2 s (atomic replace, no fsync).
- **Live** iff the process is (same test as a lease, §5.1b). Records of dead processes are ignored by readers and
  deleted by the next claim.
- Claiming checks the other live records under the lock: a live record of ANOTHER process for the same (modelId, variant)
  makes `install` throw `downloadInProgress(bundleId)`; no second download of the same blobs starts. (The part lock of
  §5.1 still serialises two downloaders of one blob; this makes the second one visible and refuses it early.)
- UIs show a model with a foreign live record as "Downloading in <App>…" (with `bytesDone / bytesTotal`), not "Not
  installed", and disable Get / Switch for it. When the record disappears the next reload shows the result.

**Paused downloads.** When the user quits an app that is downloading, the app asks (Quit / Keep downloading). On Quit it
writes `downloads/paused-<bundleId>.json` (`[{"rowId","modelId","variant"}]`) and stops; the `.part` files stay. The next
launch reads and deletes the file and offers Resume on those rows (Get resumes at the part's length, §5.1 step 3).

### 4.2 `installs.json`

A client reads `requirements` and `installed` entry by entry. An entry it cannot decode (an unknown `variant` or `origin`, a
missing field) is **not listed** as installed or required by that client, and is never modified or removed by it. When the
client rewrites the file it keeps, byte for byte after canonical re-encoding: every unknown top-level field, every unknown field
of an entry it does decode, and every entry it cannot decode. Identity of an entry, for matching the typed view to what is on
disk, is its natural key: `(app, modelId, variant)` for a requirement, `(modelId, variant, release)` for an installed model; a
key a client removed is removed, nothing else is merged.

```json
{ "schema": "quantum-installs/1",
  "requirements": [
    { "app": "com.exalandru.qis", "modelId": "ltx-2.5", "variant": "q6", "minRelease": 3 } ],
  "installed": [
    { "modelId": "ltx-2.5", "variant": "q6", "release": 3, "manifestSha256": "…",
      "origin": "published", "licenseId": "ltx-2-community", "licenseAcceptedAt": "…",
      "installedAt": "…" } ] }
```

---

## 5. Operations

All mutations take an **exclusive `flock` on `store.lock`**, re-read `installs.json`, write the
new version to `installs.json.tmp`, `fsync`, then `rename`. Reads take no lock.

### 5.1 Install (model, variant)

1. Resolve the manifest from the catalogue; download it; check `sha256` against the catalogue.
2. If `license.acceptance == click-through` and no `installed` entry of the same `modelId` has the
   same `licenseId` with a `licenseAcceptedAt`, stop and ask (UI). Record `licenseId` and
   `licenseAcceptedAt` on the new entry (a new license id — e.g. a changed upstream license — asks again).
3. For each file whose blob is missing: download to `tmp/<sha256>.part` (resumable with HTTP
   Range; downloaders of one blob are serialised by a never-deleted `tmp/<sha256>.part.lock`), hash while writing, check `bytes` + `sha256`, `chmod 0444`, `rename` to its blob path.
   A mismatch deletes the part and fails the install; no partial state is published.
4. Under lock: write the canonical manifest to `manifests/…`, add to `installed`, add the
   caller's requirement.

Invariant: a manifest exists in `manifests/` ⇒ all its blobs exist and were verified.

### 5.1b Leases

One lease file per process, `leases/<pid>-<bundleId>.json`, written atomically under the store lock:

```json
{ "schema": "quantum-lease/1", "pid": 4242, "processStart": "1764930000.123456",
  "bundleId": "com.exalandru.qis", "manifests": ["<manifestSha256>"], "installDigests": ["<sha256>"] }
```

- `manifests`: manifests resolved and not yet released by this process (§5.2).
- `installDigests`: blob digests of installs in progress (§5.1): written before the first blob
  download, removed after the manifest is written or the install fails.
- A lease is **live** iff `pid` exists (`kill(pid, 0)` succeeds or fails with `EPERM`) and the
  process start time read with `proc_pidinfo` equals `processStart` (pid reuse cannot fake
  liveness). Dead leases are ignored and deleted by GC.
- A lease file that cannot be decoded (e.g. a newer `quantum-lease/2`) whose file-name pid is a
  running process makes GC refuse to run (fail closed): what it protects is unknown.

### 5.2 Resolve (app load path)

`resolve(modelId, variant) → ResolvedModel`: pick the highest installed release ≥ the app's
`minRelease`, add its `manifestSha256` to the process lease (§5.1b), and
return a map *logical path → blob URL*. Loaders open blob URLs; they never receive a directory
(ADR 0002). The lease is removed on unload or process exit (stale leases = dead pid, ignored).
Blob URLs carry no file extension and have no sibling files: loaders must open a blob by content
(e.g. MLX `mlx_load_safetensors` on the path, not mlx-swift's extension-dispatching `loadArrays(url:)`),
and everything a loader needs besides the bytes (precision, bits, group size) comes from the
manifest through the app's job, never from a file next to the weights.

### 5.3 Remove requirement / GC

- An app uninstall, a variant switch or an update removes or replaces the app's requirement.
  Adding a requirement that already exists for (app, modelId, variant) keeps one entry with
  `minRelease = max(old, new)`.
- **GC** (under lock): a manifest is *live* if a requirement matches it (same model + variant,
  release ≥ minRelease, and it is the highest such installed release) or a live lease names it.
  Delete non-live manifests (file + `installed` entry; manifest files with no `installed` entry
  are orphans and deleted too), then every blob referenced by no remaining manifest and by no live
  lease's `installDigests`. Then delete `tmp/*.part` files older than 24 h whose `<part>.lock` can
  be taken without waiting. The blobs a manifest keeps alive are the `sha256` of `components.*.files[]` and `files.*`; a client that
  cannot decode a kept manifest (or an `installs.json` entry, §4.2) reads these digests from the raw JSON and keeps those blobs
  and that manifest file. Only if a kept manifest has no readable digests does GC refuse (a typed error) and delete nothing.
  `*.lock` files are never deleted (deleting a lock file other processes
  wait on would let two downloaders write the same part).

### 5.4 Update

Installing release N+1 reuses unchanged blobs. Release N stays until GC finds it non-live
(no requirement resolves to it and no lease holds it), so a running app is never pulled from
under its feet.

### 5.5 Verify

On demand (Portal "Verify models"): re-hash every blob; a mismatch removes the blob and, under the
lock, every manifest referencing it (file + `installed` entry). Requirements are kept, so the UI
shows those models as "required but not installed" with a Repair action (= reinstall). The load
path does not re-hash.

### 5.6 Register a local conversion (ADR 0006)

A converter hands the store a `local-conversion` manifest and the `VerifiedFile`s it produced.
For each `from` component, the referenced published model+variant+release MUST already be installed
and its manifest MUST list the same `path`, `bytes`, `sha256`; otherwise the registration is
refused. Converted files are published as blobs, then manifest + `installed` entry + requirement
are written under the lock, exactly as in §5.1 step 4.

---

## 6. Hugging Face repository layout (published models)

```
quantum-suite/<Name>-Quantum-MLX      (name constrained by the license, e.g. "Krea…" prefix)
├── README.md                          model card: upstream, changes made, license summary
├── LICENSE                            upstream license text, verbatim
├── NOTICE                             required attributions + "modified by" statement
├── common/<component>/…               files identical across variants
├── q8/quantum-model.json  q8/<component>/…
├── q6/quantum-model.json  q6/<component>/…
└── q4/quantum-model.json  q4/<component>/…
```

Files under `common/` are uploaded once; each variant's manifest references them through
`remote`. Gated repos only where the license requires it (ADR 0003).

---

## 7. Mapping from current per-app formats

| Today | Becomes |
|---|---|
| QIS/QFM `formatVersion`, `predicateVersion`, `family` | `engine.*` |
| QIS/QFM `bits`, `groupSize` | `quantization.bits`, `quantization.groupSize` |
| QIS component `quantized`, `bits` | `components.<c>.precision` |
| QFM `keepBF16Kinds` / `storedAt8Kinds` | `quantization.keepBF16` / `componentPrecision` |
| QFM `tokenizerSource` (local path) | removed (tokenizer is a normal component) |
| QIS/QFM `sourceRepo`, `sourceRevision` | `provenance.sources[0]` (more entries for companion repos) |
| QIU `source{repo,revision,files}` | `provenance.sources[]` (+ upstream hashes kept in the publish log, not the manifest) |
| QVU `manifest.json` (`converter`, `mlx_swift`, `numz_commit`, source hashes) | `provenance.converter`; mlx version in the converter commit |
| QIS `Catalogue.swift` distribution fields (`hfRepoID`, `snapshotRevision`, `requiredFiles`, `downloadSizeBytes`, `licenceName/URL`, `gates`) | catalogue + manifest; capabilities stay in the app |

The per-app formats are removed, not read (no legacy, ADR 0002).

---

## 8. Validation

- Golden JSON fixtures for manifest / catalogue / installs, with canonical-form hash vectors.
- Store client tests: interrupted download + resume, bad sha256, two processes installing the
  same model, GC with blobs shared between variants, GC with a live lease, catalogue rollback
  refusal, unknown schema major refusal (update required).
- Forward compatibility (QuantumKit `ForwardCompatibilityTests`): hand-written fixtures of a newer writer (a `q5` variant, an
  unknown `origin`, `acceptance: "gated-v2"`, schema `quantum-catalog/1.1` and `/2`, an `installs.json` with an unknown
  field, entry and top-level key, a `store.json` with `minClient`) must be read, skipped or refused as §2.4 and §2.5 say, and
  a rewrite by this client must keep what it does not know.
- `provenance.sources` rules (non-empty, 40-hex revisions, unique `(repo, revision)`, legacy keys refused)
  are covered by `FormatTests` in QuantumKit and the recipe tests in QuantumPublish.
- Publish script dry-run on LTX-2.5 q8/q6: `common/` dedup measured (expected ≈ 2.7 GB of
  shared VAE / audio VAE / upscaler / tokenizer, observed on the current local q8/q6).

## 9. Open points

- Manifest signing (beyond HTTPS + sha256 pinning) — deferred (ADR 0003 open question).
- Team ID for the container name (ADR 0001).

## 10. Changelog

- **2026-12-10** — `provenance.sources[]` replaces `sourceRepo` / `sourceRevision` (§2.1, §2.2, §7). A model built
  from several upstream repos (e.g. `krea-2-styles`: nine LoRA repos; LTX-2.5: weights repo + tokenizer repo) now names
  all of them. Breaking, with no alias or fallback: no app that reads store manifests had been published, so the
  schema identifier stays `quantum-model/1`. Every live manifest is re-emitted with a release bump (QuantumPublish
  `tools/reemit_manifests.py`).
- **2026-12-11** — Catalogue entries gain `kind` (`video | image | upscaler | music | text`, §3.2): optional for readers,
  required for new publications, set by each recipe. Additive within `quantum-catalog/1`. Catalogue sequence 25 carries it
  for every model.
- **2026-12-11** — `kind` gains `safety` (safety classifiers, §3.2): additive, no schema change. Older readers decode it as an
  unknown kind and list it under "Other". First model: `content-filter-freepik`.
- **2026-12-11** — §4.4 (additive): `storeChanged` notification + file watching, `downloads/` in-progress records (`quantum-download/1`) and paused-download files. Older writers that post nothing and write no record keep working: readers fall back to the file watcher, and their downloads show as before.
- **2026-12-13** — Forward compatibility (§2.2 `requires.storeClient`, §2.4, §2.5, §4.1 `minClient`, §4.2, §5.3). Schema is
  `<name>/<major>[.<minor>]`; a higher major is "update required"; per-entry tolerance in the catalogue (skip and count, never
  guess); `store.json` gains the optional `minClient`; clients that rewrite `installs.json` / `store.json` keep what they do not
  know; GC lists blobs from the raw JSON of a manifest it cannot decode. Additive within `/1`: no schema identifier changes,
  and the readers that predate it are as strict as before.
