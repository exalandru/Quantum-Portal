# Quantum Portal

![The Models view: every model of the suite in one list, grouped by kind](assets/screenshots/models.png)

**The Quantum Suite is a family of macOS apps that make images, video, music and finished encodes entirely on your Mac.**
They are free, open source and run locally on Apple Silicon: no account, no cloud, no subscription, and nothing you make
leaves the machine.

**Quantum Portal is the front door.** It installs, updates and opens the suite's apps, and it manages the AI models they
share. Install a model once and every app that needs it uses the same copy: the Upscaler and Image Studio never download
the same file twice, and removing a model you no longer use gives the disk space back in one click.

For example: you install Quantum Image Studio and Quantum Upscaler from the Portal, pick the models you want in the
Models view (Krea 2 Turbo to make pictures, SeedVR2 to upscale them), and the Portal shows how many gigabytes they take,
which app needs which model, and lets you move the whole store to an external drive when your internal disk fills up.

## What the Portal does

- **Apps**: one list of the suite's apps with their version, what each one is for and the models it needs. Open an app,
  or install and update it from its GitHub release (the download is checked against the release's SHA-256 digest and
  signature before it replaces anything).
- **One shared model store**: every model lives once, in one place, for all the apps. Models are published ready to use
  (q8, q6 or q4 precision) by the [`quantum-suite`](https://huggingface.co/quantum-suite) organisation on Hugging Face,
  and every file is verified when it is installed.
- **Install and remove models**: browse the catalogue grouped by kind (Video, Image, Upscalers, Music & audio, Text
  encoders & Prompt rewriters), see size and licence before you download, pick a precision, and see which models each app
  uses. Each model card says which app or model it is **used by**.
- **Move the store anywhere**: **Move Store…** copies the model files to another drive or folder, checks them, and only
  then deletes the old copy. The apps follow, because they all read the same setting. Other Quantum apps wait until the move is
  finished, and downloads that are not finished are discarded and start again after the move.
- **Activity**: downloads, installs and moves in progress, with what is left to do.
- **Optional**: every app works without the Portal. The Portal is a convenient manager on top of the same store; an app
  can install its own models from its **Models…** sheet.

![The Apps view: the suite's apps with their installed versions, and the models Quantum Image Studio uses](assets/screenshots/apps.png)

![The Upscalers section of the Models view](assets/screenshots/models-upscalers.png)

## The apps

| App | What it is for | Status |
|---|---|---|
| [Quantum Image Studio](https://github.com/exalandru/Quantum-Image-Studio) | Generate images and short video clips with sound from a prompt: Krea 2, Qwen-Image 2.1, Ideogram 4.6, LTX-2.5 and more | 3.1.0 release candidate |
| [Quantum Upscaler](https://github.com/exalandru/Quantum-Upscaler) | Rebuild low-resolution video and photos, illustrations and anime stills at 4K and beyond | 1.1.0 release candidate |
| [Quantum Music Composer](https://github.com/exalandru/Quantum-Music-Composer) | Write songs with vocals or instrumentals from a description and lyrics | 1.1.0 release candidate |
| [Quantum Media Encoder](https://github.com/exalandru/Quantum-Media-Encoder) | Turn clips into ProRes masters and H.264 / HEVC deliverables with your Mac's encoders; needs no models | 1.1.0 release candidate |
| Quantum Portal (this app) | Install, update and open the apps; manage the shared models | 1.0.0 release candidate |

QuantumKit, the Swift package every app shares (the model store client, the design system and the Models sheet), is at
[Quantum-Kit](https://github.com/exalandru/Quantum-Kit).

## Privacy

Everything runs on your Mac. There are no accounts, no telemetry and no analytics. The only network traffic is what you
ask for: the model catalogue and model downloads from Hugging Face, and the list of releases of the suite's apps from
GitHub. An optional Hugging Face access token, needed only for gated models, is kept in the macOS Keychain and sent to
huggingface.co only. The suite is free and open source, and stays so.

## Requirements

- A Mac with Apple Silicon (M1 or later) running macOS 14 or newer. The Portal itself is a 5 MB app.
- **Memory and disk depend on the apps and models you choose**, not on the Portal. The Portal shows your Mac's chip and
  memory in its toolbar and the free space of the store's drive in the Models view. As a guide:
  - Quantum Media Encoder needs no models.
  - Quantum Upscaler: Hone needs any Apple Silicon Mac; SeedVR2 needs about 22 GB of memory for a 480p shot ×2, so 32 GB
    or more is recommended; 3 to 9 GB of disk per SeedVR2 model.
  - Quantum Music Composer: 16 to 24 GB of memory depending on the model; 3 to 13 GB of disk per model.
  - Quantum Image Studio: from 16 GB (Anima) to 24–32 GB for most image models, 48 GB for H3-Image and 64 GB or more for
    LTX-2.5 video; 6 to 67 GB of disk per model. Each app's README has the exact table.
- Free disk space for the models you install plus their download. The store can live on an external drive.

## Install

1. Download `Quantum-Portal-1.0.0.dmg` from the [releases page](https://github.com/exalandru/Quantum-Portal/releases),
   open it and drag **Quantum Portal** onto **Applications**.
2. The app is not notarized yet. The first time, macOS will refuse to open it: go to **System Settings › Privacy & Security** and click **Open Anyway** (shown after the first launch attempt), or clear the quarantine flag once
   with `xattr -dr com.apple.quarantine "/Applications/Quantum Portal.app"`.
3. Launch the Portal, open **Apps** and install the apps you want, then open **Models** to install their models.

The first release is a release candidate (`v1.0.0-rc.1`, published as a GitHub pre-release). The Portal offers release candidates of the apps
(`v1.1.0-rc.1`, shown as **1.1.0 RC 1**) while **Settings → Updates → Test versions** is on. It is on by default in a release candidate of the Portal and off by default in a final; a choice you
made earlier is kept. A release candidate you installed is updated to the final when it ships, never downgraded.

## Where your files are

| What | Where |
|---|---|
| The model store's index | `~/Library/Application Support/com.exalandru.common`, or the folder in `QP_STORE_ROOT` when that is set |
| Model files | Next to the index, or wherever **Move Store…** put them |
| Portal's own data (activity log) | `~/Library/Application Support/com.exalandru.portal/` |

To remove the Portal, delete the app and its Application Support folder. Models stay in the store for the apps; remove
them from the **Models** view first if you want the space back.

## Building from source

You need Xcode. Quantum Portal depends on [QuantumKit](https://github.com/exalandru/Quantum-Kit) by relative path, so
clone the two side by side.

```sh
make app       # dist/Quantum Portal.app (ad-hoc signed)
make dmg       # dist/Quantum-Portal-<version>.dmg
make test      # unit tests, guarded by a time and memory limit
make run       # build and open the app
make help      # every target
```

## For contributors

- [docs/VISION.md](docs/VISION.md): why the Portal exists, scope, principles, repositories.
- [docs/STATUS.md](docs/STATUS.md): the state of every repository of the suite and what is left to do.
- [docs/adr/](docs/adr/README.md): the architecture decisions; [docs/specs/model-store-format.md](docs/specs/model-store-format.md):
  the format of the shared store.

## Licence

Quantum Portal is Apache-2.0 (see [LICENSE](LICENSE)). The models it installs keep their own licences, shown on each card
before you download.
