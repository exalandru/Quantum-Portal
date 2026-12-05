# Model license audit: Quantum Suite (pre-quantized MLX derivatives on HF `exalandru`)

Question: may we publish q8/q6/q4 MLX derivatives of each model on Hugging Face (`exalandru`) and have free or paid macOS apps download them?
Not legal advice. Every verdict below cites a page I read; quotes are verbatim.

## Method and caveats
- `web_extract` failed in this session ("search-only backend"). I fetched the primary files directly with `curl` from `huggingface.co/<repo>/raw/<pinned-rev>/...`, the HF `/api/models/.../tree/<rev>` listing, and GitHub raw. `web_search` snippets were used only where a page was gated.
- **Gated pages I could not read at the pinned revision (401):**
  - `krea/Krea-2-Turbo` README and LICENSE.pdf. I read the same agreement on `https://krea.ai/krea-2-licensing`, which the HF README links via jsDelivr. I could not text-extract the PDF, so wording differences are possible.
  - `Lightricks/LTX-2.5` README and LICENSE. I read `https://raw.githubusercontent.com/Lightricks/LTX-2/main/LICENSE-2_x` (the "LTX-2.x Community License", amended Nov 11 2026), which the HF license tag `ltx-2.x-community-license-agreement` points to. I did not read it at the pinned HF revision.
  - `stabilityai/stable-diffusion-2-1-base` (401). Its terms are **UNKNOWN** here beyond the "OpenRAIL++" label.
  - `nvidia/Cosmos-Predict2-2B-Text2Image` README (gated). I read the NVIDIA Open Model License itself.
- Quantizing or converting weights to MLX is a "modification". Every license below treats it as a derivative or modified file, so the derivative clauses apply.

---

## 1. MiniMaxAI/MiniMax-H3-Image @8ced600 (QIS) — **NOT ALLOWED (territory)**
- License: MiniMax-H3-Image Community License Agreement. https://huggingface.co/MiniMaxAI/MiniMax-H3-Image/raw/8ced60068623def5b74b4d10558117cb61d6482d/LICENSE (README: `license: other`).
- Territory is the decisive clause. Applicable Territory is "worldwide, excluding the Excluded Territories", and "'Excluded Territories' means the European Union, the United Kingdom, the Republic of Korea and the United States of America." §V.4: "You may not use, reproduce, modify, distribute, or display the MiniMax-H3-Image Works or any of their Outputs or results outside the Applicable Territory." Exhibit A item 1 repeats it: "Use outside the Applicable Territory".
  - If the publisher (EU?) or the users are in the EU, UK, KR or US, publishing and use are unlicensed. A macOS app audience is mostly in the US and EU.
- Redistribution of modified or quantized weights: conditional. §II/III allow it only inside the territory, with conditions below.
- Commercial use: threshold. §IV.1: separate written authorization "if the Annualized Revenue of you and/or your affiliates exceeds 1 Million USD, or, you provide Hosted Service(s) to any Third Parties". §IV.2: "You shall prominently display 'MiniMax-H3-Image' on the user interface of commercial product or service".
- Ship: a copy of the Agreement to recipients, "prominent notices" on modified files, and a NOTICE: "MiniMax-H3-Image is licensed under the MiniMax-H3-Image Community License Agreement, Copyright © 2026 MiniMax. All Rights Reserved." (§III.4).
- Derivatives: §III says no "additional or different terms" except §V and Exhibit A. §V.2: "you must bind each recipient or user to enforceable terms at least as protective as … Exhibit A" and notify them. Derivatives include models distilled from it (§I.11).
- Further restrictions: §V.3 forbids using Works or Outputs "to improve any other artificial intelligence model". §V.5 requires safeguards and a violation-reporting mechanism for any product that generates Outputs.
- Gating: not required by text. §III.1 requires giving a copy of the Agreement, and the AUP binding is mandatory (§V.2).
- Naming: no prefix rule. The "MiniMax-H3-Image" mark is licensed only for the "Powered by" display, and other MiniMax marks are not licensed (§VI.2).
- App end users: must be bound to the AUP and territory (§V.2, Exhibit A). The AUP bans military use, unmarked machine-generated content in public environments, and more.
- The PE prompt-enhancer (`MiniMax-H3-Image-PE`) is "part of MiniMax-H3-Image" and under the same Agreement. It was derived from Qwen3.8-27B, which the license says is Apache 2.0 (not verified by me).

## 2. Qwen/Qwen-Image-2.1 @d26bb61 (QIS) — **PUBLISH ALLOWED (non-commercial); app use depends on QIS being non-commercial**
- Re-read 2026-12-05: §2a grants use, reproduction, **distribution and derivative works** for Non-Commercial purposes (= "research or evaluation purposes only", §1i). §3 explicitly allows distributing derivative works "as part of a product or service" subject to §2, with: copy of the Agreement to every recipient (§3a), prominent "modified" notices (§3b), the exact NOTICE text (§3c). §4c: "Qwen" must not be the primary name of the derivative. Nothing forbids publishing quantized weights; the limit is the *purpose* of our distribution: a free, non-monetized download that passes the license to the user is defensible; a paid app, paid suite, or any revenue tied to QIS makes our distribution commercial and requires a license (model-business@notice.qwencloud.com). End-user commercial use is the user's breach, provided we pass the Agreement and label the model "research/evaluation only" in-app.
- License: Qwen RESEARCH LICENSE AGREEMENT (Release Date Sept 20 2026). https://huggingface.co/Qwen/Qwen-Image-2.1/raw/d26bb61231c349cf6b7896fa83353113880e1ba3/LICENSE. README metadata: `license_name: qwen-research`.
- Commercial: no. §2.a: "…to use, reproduce, distribute, copy, create derivative works of, and make modifications to the Materials FOR NON-COMMERCIAL PURPOSES ONLY." §1.i: "'Non-Commercial' shall mean for research or evaluation purposes only." §2.b: no commercial purpose "without obtaining a separate commercial license" (model-business@notice.qwencloud.com).
  - A paid app is out. A free consumer app for creative use is also not "research or evaluation", so I treat it as outside the grant.
- Redistribution of modified or quantized weights: conditional. §3 allows it for non-commercial use only, "Subject to Section 2".
- Ship: a copy of the Agreement; "prominent notices stating that you changed the files"; a Notice file: "Qwen is licensed under the Qwen RESEARCH LICENSE AGREEMENT, Copyright (c) 2026 Hangzhou Tongyi Laboratory Technology Co., Ltd. All Rights Reserved." (§3.a-c).
- Derivatives: §3.d lets you add different terms for your modifications, provided the work otherwise complies. §4.b: if used to train or improve an AI model, display "Built with Qwen" or "Improved using Qwen" in the product documentation.
- Naming: §4.c "You shall not use 'Qwen' as the primary name or identifier of any derivative works or products". Descriptive use ("fine-tuned from Qwen Image") is fine.
- Gating: the repo is not gated (`gated: False`). Acceptance is "By clicking to agree or by using". The license text does not require a gate.
- App end users: no explicit pass-through, but the non-commercial grant does not extend to them either.
- **VAE:** Qwen-Image-2.1 ships its own `vae/` (`AutoencoderKLQwenImage21`), covered by the same research license. It is a different component from the VAE VOSR uses (see §8).

## 3. krea/Krea-2-Turbo @98e0fe1 (QIS) — **CONDITIONAL (revenue < $1M, strict flow-down)**
- License: Krea 2 Community License Agreement (HF `license_name: krea-2-community-license`). https://krea.ai/krea-2-licensing. HF gating metadata is `gated: auto`, and the README links the PDF + AUP https://www.krea.ai/krea-2-use-policy.
- Commercial: threshold. §2.3: "Commercial Use … is permitted only if you (including all affiliated entities under common ownership or control) have total company-wide annual revenue of less than one million United States dollars ($1,000,000 USD) … including all revenue from all sources." At or above the threshold you must stop commercial use and get an enterprise license (opensource@krea.ai).
  - "Commercial Use" is defined as use "in connection with any business, trade, or commercial activity". That covers a free app that promotes a paid product.
- Redistribution of modified or quantized weights: yes. §2.1 grants the right to "distribute … create Derivatives". "Derivative" explicitly includes "fine-tuned, distilled, or merged" versions. Conditions follow.
- Ship (§3.1): "(a) provide a copy of this Agreement and require each recipient to be bound by the Terms of this Agreement; (b) include 'Krea' at the beginning of any such AI model name (e.g., 'Krea 2 [Your Model Name]'); and (c) retain the following attribution notice within a 'Notice' text file: 'Krea 2 is licensed under the Krea 2 Community License Agreement. For more information, visit https://krea.ai/krea-2-licensing.'" §3.2: the notice must state you modified the model, and your terms must not conflict.
- Naming: **required prefix "Krea"**, e.g. `exalandru/Krea-2-Turbo-MLX-q4`. You must not imply official status (§3.2(c)).
- Same license or policy: yes. Recipients must be bound (§3.1a), and the AUP is incorporated (§4.4).
- Obligations toward users: §4.2 requires content filtering: "You must implement reasonable and appropriate Content Filter measures". Examples include NSFW classifiers and moderation workflows. §4.3 requires AI disclosure where the law requires it. §4.1(c) bans removing provenance or watermarking mechanisms.
  - The app needs an NSFW or safety filter and an in-app acceptance of the license and AUP.
- Gating: Krea gates its own repo (`auto`). The license does not literally mandate a gate, only that recipients be bound. An Unsloth mirror (`unsloth/Krea-2-Turbo`) republishes ungated and says "The weights are unmodified", so a public mirror is tolerated in practice. For our repo, a gate or explicit in-app click-through is the defensible way to show recipients are bound.
- Text encoder: separate upstream component. `text_encoder/config.json` (mirror `unsloth/Krea-2-Turbo`) has `"architectures": ["Qwen3VLModel"]`, hidden size 2560, 36 layers. That matches Qwen3-VL-4B, but I did not verify it is that exact checkpoint. The HF API shows `Qwen/Qwen3-VL-4B-Instruct` = `apache-2.0`. VAE is `AutoencoderKLQwenImage`, i.e. the Qwen-Image VAE (original `Qwen/Qwen-Image` = Apache-2.0). Treat the text encoder and VAE as Apache-2.0 with LICENSE and NOTICE retained. The Krea license still governs the bundle you distribute.

## 4. circlestone-labs/Anima @6e0b2da (QIS) — **NOT ALLOWED for apps (non-commercial + NVIDIA)**
- Licenses: (a) CircleStone Labs Non-Commercial License v1.2, https://huggingface.co/circlestone-labs/Anima/raw/6e0b2da2112573380abfb6a1435a60a994b254f2/LICENSE.md. (b) NVIDIA Open Model License, https://www.nvidia.com/en-us/agreements/enterprise-software/nvidia-open-model-license/ (Last Modified Oct 24 2025).
- Lineage: README `base_model: nvidia/Cosmos-Predict2-2B-Text2Image`. README: "this model constitutes a 'Derivative Model' of Cosmos-Predict2-2B-Text2Image, and therefore is subject to the NVIDIA Open Model License Agreement insofar as it applies to Derivative Models." The footer says "Built on NVIDIA Cosmos."
- Commercial: no. §2.b: "You may only access, use, Distribute, or create Derivatives … for Non-Commercial Purposes". §1.c: "use (a) for revenue-generating activity, (b) in direct interactions with or that has impact on third-party end users, or (c) to train, fine tune, or distill other models for commercial use … is not a Non-Commercial Purpose."
  - README: disallowed without a license are "embedding the model weights inside a monetized game or other product" and "using the model to power some feature as part of a larger, monetized product". Any app that serves end users (even free) falls under 1.c(b). Generated images may be used commercially (§2.e).
  - Commercial license: tdrussell@circlestone.ai.
- Redistribution of modified or quantized weights: conditional, non-commercial only. §3: copy of the License, plus the attribution notice, plus a statement that the model was modified (§3.d). §2.c: "Persons operating in an individual capacity may sell Derivatives" (weights only, "not … any larger product, tool, or feature which incorporates the Model").
- Derivatives: §3.d(ii) says recipient terms must not conflict. §4.d forbids terms that alter or restrict the License.
- NVIDIA terms: the NVIDIA license is commercially permissive. "Models are commercially usable. You are free to create and distribute Derivative Models." Its redistribution conditions: "include the following attribution notice within a 'Notice' text file: 'Licensed by NVIDIA Corporation under the NVIDIA Open Model License'" and "you will include 'Built on NVIDIA Cosmos' on a related website, user interface, blogpost, about page, or product documentation". The Guardrail clause terminates your rights if you bypass a safety guardrail without a substantially similar one. The stricter CircleStone NC terms dominate.
- Gating: Anima is not gated. Cosmos-Predict2 is gated (`auto`). No gate is mandated by the text.
- Naming: no prefix. Don't imply official status. Export-control clauses (§4.e) apply.

## 5. google/gemma-4-E4B-it (QIS prompt rewriter) — **ALLOWED (Apache-2.0)**
- License: Apache 2.0. https://huggingface.co/google/gemma-4-E4B-it/raw/main/README.md: front matter `license: apache-2.0`, `license_link: https://ai.google.dev/gemma/docs/gemma_4_license`; header "**License**: Apache 2.0". The license page https://ai.google.dev/gemma/docs/gemma_4_license is titled "Apache License 2.0 - Gemma Docs" with description "Apache License Version 2.0 governing Gemma 4 models and software." The HF API shows `gated: False`.
- **Discrepancy:** `mlx-community/gemma-4-e4b-it-4bit` is tagged `license: gemma` (README front matter, API tags `license:gemma`). That conflicts with the upstream Apache-2.0 card, so I treat the mlx-community tag as stale or wrong. Set our own repo to `apache-2.0` and cite upstream.
- Redistribution of quantized weights: yes (Apache-2.0 §4). Commercial: yes.
- Ship: the Apache-2.0 text, a note of changes, and any upstream NOTICE. I did not find a NOTICE file in the card.
- Same license: not required (Apache permits different terms for your modifications), but keep Apache for the weights.
- Gating: not required. Naming: no restriction beyond trademark (no "Gemma" endorsement implied). End users: none.

## 6. Lightricks/LTX-2.5 @69ecadd (QFM; QVU upscaler) — **CONDITIONAL (< $10M, gated, flow-down)**
- License: LTX-2.x Community License Agreement (license date Aug 11 2026, as amended Nov 11 2026). https://raw.githubusercontent.com/Lightricks/LTX-2/main/LICENSE-2_x. HF tag: `ltx-2.x-community-license-agreement`. FAQ https://ltx.io/model/license: "the code is Apache 2.0, the model is not."
- Files at the pinned revision (HF tree API): `diffusion_models/ltx-2.5-22b-dev-transformer-bf16.safetensors` (and a comfy-int8 variant), `latent_upscale_models/ltx-2.5-latent-spatial-upscaler-x2-bf16-1.0.safetensors` and `…temporal-upscaler-x2…`, `text_encoders/gemma4-12b-with-proj-ltx-2.5-bf16.safetensors` (and an int8 variant), and `vae/`, `loras/`, `model_patches/`.
- Commercial: threshold. §2.1: licensed "for any purpose … provided however, that Entities with annual revenues of at least $10,000,000 (the 'Commercial Entities') are required to obtain a paid license for any use … of LTX-2.x and Derivatives". Revenue counts the Entity plus affiliates (§1.6). Non-commercial exceptions are in §2.2.
- Redistribution of modified or quantized weights: yes, conditional. §3: "Any Derivative of LTX-2.x … must be distributed exclusively under the terms of this Agreement … with a complete copy of this Agreement included" (§3.2). §1.5 defines Derivatives to include "any fine-tuned or adapted weights, parameters, or checkpoints", and distilled models. Quantized checkpoints qualify.
- Transfer rule (§3.5): "If the transferee is a Commercial Entity … it must obtain a paid license from Licensor prior to any use of any Derivative of LTX-2.x". "You shall not transfer any Derivative of LTX-2.x to a Commercial Entity unless such Commercial Entity has obtained the required paid license … and unless the proposed transferee has been so informed." You must notify the transferee in writing, before or when transferring.
  - A public HF repo plus an app download means we must (a) tell every downloader, and (b) not hand weights to a ≥$10M entity that lacks a paid license. The practical control is a gate or in-app acceptance with an "I am not a Commercial Entity or hold a paid license" attestation.
- Attribution and notices: §3.3 "prominent notices stating that you changed the files"; §3.4 retain all notices. There is no mandatory "Built with" string.
- Same license or policy: yes. §3.1: use restrictions (Attachment A / AUP) "MUST be included as an enforceable provision by you in any … legal agreement … governing the use and/or distribution", and you must notify subsequent users. §3.6 allows added terms only if "additive only".
- Attachment A (AUP https://static.lightricks.com/legal/ltx-acceptable-use-policy.pdf, incorporated): relevant items are #5 (machine-generated disclosure), #7 (no deepfake or impersonation without consent), #17 (military), #18 "For commercial use only: To train, improve, or fine-tune any other machine learning model", #19 no circumventing watermarking, provenance or latent disclosure, #20 no competing product "designed to replace or substitute Licensor's offerings … without obtaining a separate commercial license".
- §6 (EU AI Act / California AI Transparency Act): you "shall not remove, disable, alter, or circumvent … watermarking, content provenance, latent disclosure". Quantized checkpoints and the MLX pipeline must keep these features, and the clause must be passed on to recipients ("you shall include equivalent obligations in any agreement governing your distribution"). §13 allows Licensor to terminate on any breach.
- Text encoder: the bundled file is `gemma4-12b-with-proj-ltx-2.5`, a Gemma 4 12B plus an LTX projection. §1.9 defines LTX-2.x as all elements distributed by LTX (excluding the Apache Code), so it is covered by the LTX license. Separately, Gemma 4 is Apache-2.0 per the Google E4B-it card and license page (§5). I did not read the 12B card. No extra Gemma-specific use policy is evident. Keep Apache notices for the Gemma portion; the bundle is distributed under the LTX license.
- Standalone upscaler (QVU): the spatial x2 upscaler is LTX-2.x weights, so the same terms apply as a Derivative. It is not exempt as a standalone tool. A competing-product check (item #20) applies to a video product built on it.
- Gating: HF `gated: auto` ("Agree and Access") on the source. Our mirror should gate or click-through to satisfy §3.1/§3.5. Naming: no prefix rule, but trademarks are not granted (§8). Governing law is New York, with ICC arbitration (§§12, 14).

## 7. ByteDance-Seed/SeedVR2-3B and 7B (QVU, QIU) + numz repack — **ALLOWED (Apache-2.0)**
- License: Apache-2.0. https://huggingface.co/ByteDance-Seed/SeedVR2-3B/raw/main/README.md and `…/SeedVR2-7B/raw/main/README.md`: `license: apache-2.0`; "## 📜 License — SeedVR and SeedVR2 are licensed under the Apache 2.0." Not gated (not verified via API).
- Redistribution: yes. Commercial: yes. Ship: the Apache-2.0 text, a statement of changes, and retained notices. I did not check the GitHub repo for a NOTICE file.
- numz repack (https://huggingface.co/numz/SeedVR2_comfyUI/raw/main/README.md): front matter `license: apache-2.0`, `base_model: [ByteDance-Seed/SeedVR2-7B, ByteDance-Seed/SeedVR2-3B]`. The README's license section covers the ComfyUI code only: "The code in this repository is released under the MIT license". It adds no weight-specific terms.
  - Files at `main`: `seedvr2_ema_{3b,7b}_{fp16,fp8_e4m3fn}.safetensors`, `seedvr2_ema_7b_sharp_{fp16,fp8_e4m3fn}.safetensors`, `ema_vae_fp16.safetensors`.
  - The README says only "Add 7B sharp Models: add 2 new 7B models with sharpen output" and "`seedvr2_ema_7b_sharp_*`: Sharp variants for enhanced detail". It does not document how the sharp variants were produced, or that they derive from ByteDance's 7B. Provenance of "7b sharp" is undocumented. It is declared Apache-2.0 (low risk), but credit ByteDance and numz, and download from numz at build time rather than assuming more.
- Best practice: quantize from the ByteDance repos where possible. Keep numz as the source only for the sharp variant.
- Naming and pass-through: none beyond Apache-2.0 trademark limits.

## 8. CSWRY/VOSR @f24b306 (QIU) + DINOv2 ViT-L/14 + reused VAE — **ALLOWED for VOSR checkpoints; per-component care**
- VOSR license: Apache-2.0 (README front matter). https://huggingface.co/CSWRY/VOSR/raw/f24b3061b7f350b81e1907bdcfc27f71fb4ff3f3/README.md: "The Apache-2.0 license applies to VOSR project materials covered by the project license, including project-authored checkpoints unless a release-specific notice says otherwise. Some bundled third-party components have their own terms; the Apache-2.0 license does not replace those terms." The GitHub `cswry/VOSR` LICENSE is Apache 2.0 (I read the header).
- Per-component table in the README:
  - `VOSR2/`, `VOSR_*/`, project-authored decoder files: Apache-2.0.
  - `Qwen-Image-vae-2d/`: "Follow the applicable upstream terms of Wan2.1 and Qwen-Image". The README says it is a "2D conversion of the released 3D causal VAE weights, with the encoder from Wan2.1 and the image decoder fine-tuned by Qwen-Image". I verified `Wan-Video/Wan2.1` LICENSE.txt is Apache 2.0 and `Qwen/Qwen-Image` README has `license: apache-2.0`. This is the original Qwen-Image VAE, not the 2.1 VAE under the research license (§2). Do not swap in the Qwen-Image-2.1 VAE under the Apache assumption.
  - `stable-diffusion-2-1-base/` (and `sd21_lwdecoder.pth` is VOSR-authored): "Follow the upstream Stable Diffusion 2.1 terms … listed as OpenRAIL++". I could not read the gated SD-2.1-base page (401). Mirrors show `license: openrail++` and "CreativeML Open RAIL++-M License". Specific obligations: **UNKNOWN (not read).** Avoid redistributing that folder, or read the license first.
  - `torch_cache/`: "If this directory contains DINOv2 weights, follow the terms in the DINOv2 repository."
- DINOv2 ViT-L/14: https://raw.githubusercontent.com/facebookresearch/dinov2/main/README.md, `## License`: "DINOv2 code and model weights are released under the Apache License 2.0." LICENSE is Apache 2.0. The same README says some other released models (X-ray DINO, Cell-DINO) have FAIR Noncommercial weights, which is not ViT-L/14. Apache-2.0 requires the license text and a statement of changes.
- Redistribution of quantized weights: yes for VOSR + DINOv2 + Qwen-Image VAE (Apache). Commercial: yes. Gating: not required, repo is not gated. Naming: none. Pass-through: none for Apache components.

## 9. Phips/4xNomos2_hq_drct-l @b2a537e (QIU) — **ALLOWED with attribution (CC-BY-4.0), dataset provenance caveat**
- License: CC BY 4.0. https://huggingface.co/Phips/4xNomos2_hq_drct-l/raw/b2a537e13edc4c1108506df04ee0807ffc927d74/README.md front matter `license: cc-by-4.0` (HF API agrees; the body has a typo, "License: CC-BY-0.4"). Not gated.
- Redistribution of quantized or converted weights: yes under CC BY 4.0. I did not re-read the CC BY 4.0 legal code here, so the BY duties below are standard attribution rules, not quoted: credit "Philip Hofmann (Phhofm)", link to the source and license, and indicate that changes were made (here: conversion to MLX and quantization). Commercial use: yes under CC BY.
- Architecture: DRCT (`ming053l/DRCT`) LICENSE read: "MIT License, Copyright (c) 2024 Chia-Ming Lee". Keep the MIT notice if you ship DRCT code (the neosr arch file linked by the README is Apache-2.0 at repo level per search result).
- Dataset: README says "Dataset: nomosv2 … Pretrained Model: DRCT-L_X4". The Nomos-v2 repo (`vYLQs6/Nomos-v2`) states "License: check sources", and it is a 6000-image distillation of 14 academic and community datasets. The upstream image licenses are mixed and not summarised. Risk: training-data provenance for a CC-BY weight file is **not established**. I did not find a dataset-specific restriction on the weights. Also the DRCT-L_X4 pretrained init weights have no separate license that I could find.
- Pass-through: none. Naming: no prefix rule.

## 10. Real-ESRGAN SRVGGNetCompact (xinntao/Real-ESRGAN v0.2.5.0) — **ALLOWED (BSD-3-Clause)**
- License: https://raw.githubusercontent.com/xinntao/Real-ESRGAN/master/LICENSE: "BSD 3-Clause License, Copyright (c) 2021, Xintao Wang." Release v0.2.5.0 (https://api.github.com/repos/xinntao/Real-ESRGAN/releases/tags/v0.2.5.0) lists assets `realesr-animevideov3.pth`, `realesr-general-x4v3.pth`, `realesr-general-wdn-x4v3.pth`, and ncnn zips. The release notes (read) state no separate weights license. The BSD-3 repo license is the only declared license, and it does not carve out weights.
- Redistribution of derivatives: yes. §2: "Redistributions in binary form must reproduce the above copyright notice, this list of conditions and the following disclaimer in the documentation". §3: "Neither the name of the copyright holder nor the names of its contributors may be used to endorse or promote products derived from this software without specific prior written permission."
- Commercial: yes. Same-license requirement: no. Gating: no. Naming: no prefix, but no endorsement use of "Real-ESRGAN"/author names. Also: training data is not stated (not audited).

---

## Summary table
| # | Model | License | Publish q-variants on HF | Commercial | Gate on our repo | Must ship | Verdict |
|---|---|---|---|---|---|---|---|
| 1 | MiniMax-H3-Image | MiniMax Community (excl. EU/UK/KR/US) | Only outside excluded territories | <$1M, no Hosted Service, UI "MiniMax-H3-Image" | Not mandated; recipients bound | License, NOTICE, change notes | **NO / blocked by territory** |
| 2 | Qwen-Image-2.1 (+VAE) | Qwen Research (non-commercial) | Yes (non-commercial distribution, §2a/§3) | **No** | Not mandated; in-app acceptance + "research/evaluation only" label | License, NOTICE, change notes, no "Qwen" as primary name | **YES on HF; in app only if QIS is free and non-monetized** |
| 3 | Krea-2-Turbo (+Qwen3-VL TE, Apache) | Krea 2 Community | Yes, name must start "Krea" | <$1M company-wide | Recipients must be bound; gate recommended | License, NOTICE, "modified", AUP, content filter | **CONDITIONAL** |
| 4 | Anima (Cosmos-Predict2) | CircleStone NC v1.2 + NVIDIA Open Model | NC only (individual may sell weights) | **No** (any end-user product) | Not mandated | License, notice, "modified", NVIDIA notice + "Built on NVIDIA Cosmos" | **NO for apps** |
| 5 | Gemma-4-E4B-it | Apache-2.0 (mlx-community tag `gemma` is stale) | Yes | Yes | No | Apache text, changes | **YES** |
| 6 | LTX-2.5 (+Gemma TE, upscaler) | LTX-2.x Community | Yes, same license only | <$10M; ≥$10M needs paid license | Gate / click-through needed in practice (§3.5) | License, AUP, modified notice, anti-circumvention flow-down | **CONDITIONAL** |
| 7 | SeedVR2 3B/7B + numz | Apache-2.0 (+MIT code) | Yes | Yes | No | Apache text, changes; credit ByteDance + numz | **YES** (sharp-variant provenance undocumented) |
| 8 | VOSR + DINOv2 + Qwen-Image VAE | Apache-2.0 (per component) | Yes, except SD2.1 folder UNKNOWN | Yes | No | Apache texts, per-component notices | **YES** (skip SD2.1) |
| 9 | 4xNomos2_hq_drct-l | CC BY 4.0 (DRCT MIT) | Yes | Yes | No | Attribution, link, "changes made", MIT notice | **YES** (dataset provenance caveat) |
| 10 | Real-ESRGAN compact | BSD-3-Clause | Yes | Yes | No | Copyright + disclaimer | **YES** |

## Publishing NOT allowed or unclear
- **Not allowed:** MiniMax-H3-Image (EU/UK/KR/US excluded, §V.4 and Exhibit A item 1). Anima (non-commercial; end-user-facing use is not "Non-Commercial Purpose"). The only open path for Anima is a commercial license (CircleStone: tdrussell@circlestone.ai).
- **Conditional on the app's business model:** Qwen-Image-2.1 — publishing the quantized derivative is allowed; shipping it in QIS is compatible only while QIS (and the suite access to it) is free and non-monetized. Commercial license: model-business@notice.qwencloud.com.
- **Conditional:** Krea-2-Turbo (<$1M revenue, "Krea" prefix, content filter). LTX-2.5 (<$10M, transfer notice, flow-down of AUP and anti-watermark-removal).
- **Unclear / UNKNOWN:** SD-2.1-base terms (gated, unread); numz "7b sharp" provenance; Nomos-v2 upstream data licenses; exact Krea PDF text at the pinned revision; whether the Krea text encoder is byte-identical to Qwen3-VL-4B-Instruct; LTX license at the pinned HF revision (read from GitHub `main`).

## Recommendations for `exalandru` on HF
1. **Public, ungated, upstream license in front matter:**
   - Gemma-4-E4B-it MLX q4/q6/q8: `license: apache-2.0`, `base_model: google/gemma-4-E4B-it`, Apache LICENSE + change note. Do not copy mlx-community's `gemma` tag.
   - SeedVR2 3B/7B (+ numz sharp): `apache-2.0`, LICENSE, credit ByteDance-Seed and numz.
   - VOSR + DINOv2 + Qwen-Image-vae-2d: `apache-2.0` with per-component NOTICE. Leave out `stable-diffusion-2-1-base/` unless you read its license.
   - 4xNomos2_hq_drct-l: `license: cc-by-4.0`, attribution to Philip Hofmann + "converted/quantized by exalandru", MIT notice for DRCT code.
   - Real-ESRGAN: `license: bsd-3-clause`, copyright and disclaimer file.
2. **Gated (`gated: auto` or manual), `license: other`, upstream license file + NOTICE + AUP link in the repo:**
   - Krea: repo name starting "Krea" (e.g. `Krea-2-Turbo-MLX-q4`), `license_name: krea-2-community-license`, NOTICE text exactly as in §3.1(c) plus "modified" statement. App needs a first-run license/AUP acceptance and an NSFW filter. Only proceed if group revenue is <$1M.
   - LTX-2.5: `license_name: ltx-2.x-community-license-agreement`, complete license copy, AUP, and an attestation prompt for the §3.5 Commercial Entity rule. Preserve any latent-disclosure/watermark behaviour in the MLX port. Only proceed if revenue is <$10M.
3. **Do not publish** MiniMax-H3-Image or Anima derivatives, and do not ship them in the apps, until a written commercial license is obtained. Keep QIS working with Krea plus the Apache-licensed alternatives for now.
4. In every app, show an "Open-source notices" screen (Apache/BSD/MIT/CC-BY texts), per-model license acceptance for the gated models, and download from `exalandru` only after acceptance.
