# Unraid model collection

Box verified all **33 core selections** on 31 December 2026. The [rollout log](../../TODO/model-archive.md) records the audits. The tables retain the original 28 December estimates. The [pinned locks](https://github.com/fishpen0/model-archive/tree/2f1a4a1e70bd614e31964e7c8d8dbd597851f8e7/locks) specify the exact files acquired, including exclusions of duplicate exports.

## Budget and priorities

The original estimate was 920.40 GB. The 427 archived files total **739.57 GB** (739,569,793,565 bytes). Box reported **1,110.41 GB** of headroom within the 2,000 GB budget after reports, the 150 GB reserve and scratch space. The optional 510 GB flagship remains excluded pending a separate decision. Backups need independent capacity.

The archive serves practical offline use, historical preservation and independence from hosted services. Current hardware is a desktop RTX 5070 Ti with 16 GB VRAM and 32 GB DDR4, primarily Windows. A future high-memory Mac Studio or Framework Desktop is possible. Sizes below are disk estimates, not measured memory or speed. Runtime fit remains untested. Client setup and inference are outside this archive project.

The [Qwen pilot](https://github.com/fishpen0/model-archive/blob/580679cffc69a74ac18531552e70625328df055b/catalog/qwen35-9b-q6.yaml) passed live acquisition and integrity checks. See the [live catalog](https://github.com/fishpen0/model-archive/tree/main/catalog) for activation and the [plan](../../TODO/model-archive.md) for backup and expansion status. Prioritize small usable variants, their source checkpoints and specialists. Next preserve historical and alternative training branches. Defer expensive future-machine selections until storage is reviewed.

## Selection rules

- Preserve publisher weights, tokenizers, templates, processors, configuration, model cards, license notices and necessary shards. **Repo** budgets the full published tree. Review actual dependencies and redundant formats before freezing a file list. Links point to discovery pages. Locks pin the acquisition revision.
- Different parameter counts, base, instruct, distilled and modified checkpoints represent distinct training or edits. Keep meaningful use cases across sizes. A hybrid model with selectable thinking modes can cover routine and reasoning work. Only add an intermediate size or precision when it fills a gap.
- Keep one practical GGUF per target by default. Prefer documented conversions from the original checkpoint. Preserve special trained quantizations and hard-to-reproduce variants. Defer MLX until the hardware exists. Pair adapters with their exact parent revisions.
- Keep stock models alongside modified versions. Treat refusal rates as behavior measurements only. Compare quality at matched precision where possible. Check derivative terms separately, especially the Gemma Heretic metadata versus Google's Apache 2.0 card.
- Preserve older models when a specific capability or dependency survives. For example, [OpenAI's Whisper guidance](https://github.com/openai/whisper#command-line-usage) explains why both speech checkpoints are useful.
- Leave Kimi K3.1 Pro and Hy4 out at roughly 1.55 TB each. Defer a creative-writing fine-tune until a specific checkpoint is evaluated. Additional base models, LoRAs, video pipelines and runtime bundles have no committed allocation here.

## Inventory

Each row is one acquisition selection. A model may have both an original and a runtime row. Group letters match the original inventory and do not prescribe download order.

### A. Current hardware candidates (47.64 GB)

| Repository | Selection | GB | Why keep it |
|---|---|---:|---|
| [Qwen/Qwen2.5-Coder-1.5B](https://huggingface.co/Qwen/Qwen2.5-Coder-1.5B/tree/main) | Repo | 3.1 | Fast inline code completion and an inexpensive base for adapter trials. The 7B instruct model serves a different job. |
| [Wan-AI/Wan2.1-T2V-1.3B](https://huggingface.co/Wan-AI/Wan2.1-T2V-1.3B/tree/main) | Repo | 17.6 | Small 480p video pipeline for a 16 GB GPU. Defer 24 GB-class video workflows. |
| [ggml-org/gemma-4-12B-it-GGUF](https://huggingface.co/ggml-org/gemma-4-12B-it-GGUF/tree/main) | gemma-4-12B-it-Q4_0.gguf + mmproj-gemma-4-12B-it-Q8_0.gguf | 7.38 | Everyday assistant with vision. Keep the matching projector for image input. |
| [ggml-org/gpt-oss-20b-GGUF](https://huggingface.co/ggml-org/gpt-oss-20b-GGUF/tree/main) | gpt-oss-20b-MXFP4.gguf | 12.1 | Local reasoning and debugging with native MXFP4. Allow extra memory for context. |
| [unsloth/Qwen3.5-9B-GGUF](https://huggingface.co/unsloth/Qwen3.5-9B-GGUF/tree/main) | Qwen3.5-9B-Q6_K.gguf | 7.46 | First pilot. A text-only coding assistant with VRAM headroom for longer prompts. |

### B. Publisher checkpoints and specialists (320.16 GB)

| Repository | Selection | GB | Why keep it |
|---|---|---:|---|
| [PaddlePaddle/PaddleOCR-VL-1.5](https://huggingface.co/PaddlePaddle/PaddleOCR-VL-1.5/tree/main) | Repo | 1.93 | Extract tables and layout from scanned paperwork before indexing it. |
| [Qwen/Qwen3-8B-Base](https://huggingface.co/Qwen/Qwen3-8B-Base/tree/main) | Repo | 16.4 | General pretrained checkpoint for future tuning without inheriting an assistant's post-training. |
| [Qwen/Qwen3-Embedding-0.6B](https://huggingface.co/Qwen/Qwen3-Embedding-0.6B/tree/main) | Repo | 1.21 | Build a local semantic index. Preserve the encoder revision used for each index. |
| [Qwen/Qwen3-Reranker-0.6B](https://huggingface.co/Qwen/Qwen3-Reranker-0.6B/tree/main) | Repo | 1.21 | Reorder search candidates after retrieval. Different role from the embedding model. |
| [Qwen/Qwen3-TTS-12Hz-0.6B-CustomVoice](https://huggingface.co/Qwen/Qwen3-TTS-12Hz-0.6B-CustomVoice/tree/main) | Repo | 2.5 | Offline speech synthesis to complement Whisper transcription. |
| [Qwen/Qwen3.5-9B](https://huggingface.co/Qwen/Qwen3.5-9B/tree/main) | Repo | 19.3 | Publisher checkpoint behind the pilot. Enables future conversions and comparison with Heretic. |
| [Qwen/Qwen4-35B-A3B](https://huggingface.co/Qwen/Qwen4-35B-A3B/tree/main) | Repo | 114.0 | Sparse tool use and vision. Extra embedding weights make the parameter label a poor guide to storage. |
| [black-forest-labs/FLUX.2-klein-4B](https://huggingface.co/black-forest-labs/FLUX.2-klein-4B/tree/main) | Repo | 23.7 | Compact image generation and editing. Preserve the encoders, decoder and pipeline configuration. |
| [google/gemma-4-12B-it](https://huggingface.co/google/gemma-4-12B-it/tree/main) | Repo | 24 | Publisher reference for the day-to-day GGUF and the modified Gemma comparison. |
| [google/gemma-4-E2B-it](https://huggingface.co/google/gemma-4-E2B-it/tree/main) | Repo | 10.3 | Lower-memory multimodal tier with audio input, useful when the 12B is too heavy. |
| [meta-models/Muse-Glimmer-1.5-30B](https://huggingface.co/meta-models/Muse-Glimmer-1.5-30B/tree/main) | Repo | 59.6 | Dense coding and vision reference alongside sparse Qwen4. Defer choosing a runtime quant. |
| [openai/gpt-oss-20b](https://huggingface.co/openai/gpt-oss-20b/tree/main) | Repo | 41.3 | Preserve the published 20B formats and prompt conventions. Audit duplicate exports before locking. |
| [openai/whisper-large-v3-turbo](https://huggingface.co/openai/whisper-large-v3-turbo/tree/main) | Repo | 1.62 | Fast local transcription. Keep the original large-v3 below for translation. |
| [openai/whisper-large-v3](https://huggingface.co/openai/whisper-large-v3/tree/main) | model.safetensors + configs, tokenizer, processor and license | 3.09 | Speech translation to English. OpenAI documents that Turbo was not trained for translation. |

### D. Historical and compatibility baselines (131.84 GB)

| Repository | Selection | GB | Why keep it |
|---|---|---:|---|
| [Qwen/Qwen2.5-Coder-7B-Instruct](https://huggingface.co/Qwen/Qwen2.5-Coder-7B-Instruct/tree/main) | Repo | 15.2 | Specialist code-chat baseline alongside the smaller completion model. |
| [deepseek-ai/DeepSeek-R1-Distill-Qwen-32B](https://huggingface.co/deepseek-ai/DeepSeek-R1-Distill-Qwen-32B/tree/main) | Repo | 65.5 | Preserve a larger example of reasoning distillation for future hardware. |
| [deepseek-ai/DeepSeek-R1-Distill-Qwen-7B](https://huggingface.co/deepseek-ai/DeepSeek-R1-Distill-Qwen-7B/tree/main) | Repo | 15.2 | Smaller independently trained student for comparing the same distillation family across size tiers. |
| [mistralai/Mistral-7B-Instruct-v0.3](https://huggingface.co/mistralai/Mistral-7B-Instruct-v0.3/tree/main) | Repo | 29 | Early efficient instruct model and reproducible baseline for older prompts and runtimes. |
| [stabilityai/stable-diffusion-xl-base-1.0](https://huggingface.co/stabilityai/stable-diffusion-xl-base-1.0/tree/main) | sd_xl_base_1.0.safetensors + configs and license | 6.94 | Anchor for older image workflows and SDXL adapters. Skip redundant repository exports. |

### F. Alternative alignment (64.53 GB)

| Repository | Selection | GB | Why keep it |
|---|---|---:|---|
| [cognitivecomputations/Dolphin3.0-Llama3.1-8B](https://huggingface.co/cognitivecomputations/Dolphin3.0-Llama3.1-8B/tree/main) | Repo | 16.1 | Independent instruction tuning on Llama 3.1. Preserve upstream and derivative terms. |
| [cognitivecomputations/Dolphin3.0-Llama3.1-8B-GGUF](https://huggingface.co/cognitivecomputations/Dolphin3.0-Llama3.1-8B-GGUF/tree/main) | Dolphin3.0-Llama3.1-8B-Q6_K.gguf | 6.6 | Run Dolphin locally without converting the checkpoint. |
| [igorls/gemma-4-12B-it-heretic](https://huggingface.co/igorls/gemma-4-12B-it-heretic/tree/main) | Repo | 24 | Archive the modified weights for comparison with Google's original. Keep the derivative’s gemma tag separate from [Google’s Gemma 4 license](https://ai.google.dev/gemma/docs/gemma_4_license). |
| [igorls/gemma-4-12B-it-heretic-GGUF](https://huggingface.co/igorls/gemma-4-12B-it-heretic-GGUF/tree/main) | gemma-4-12B-it-heretic-Q4_K_M.gguf | 7.38 | Text-only 4-bit runtime for the modified Gemma checkpoint. |
| [spale04/Qwen3.5-9B-heretic-GGUF](https://huggingface.co/spale04/Qwen3.5-9B-heretic-GGUF/tree/main) | Qwen3.5-9B-heretic-Q8_0.gguf + mmproj-Qwen3.5-9B-F16.gguf | 10.45 | Second modified family with vision. Preserve this specific conversion because its exact edits may be hard to reproduce. |

### C. Future hardware (356.23 GB)

| Repository | Selection | GB | Why keep it |
|---|---|---:|---|
| [ggml-org/Qwen4-35B-A3B-GGUF](https://huggingface.co/ggml-org/Qwen4-35B-A3B-GGUF/tree/main) | All 3 Q4_K_M shards + mmproj-Qwen4-35B-A3B-Q8_0.gguf | 33.53 | Ready-to-run sparse model for a larger machine. All shards and the projector belong together. |
| [ggml-org/gpt-oss-120b-GGUF](https://huggingface.co/ggml-org/gpt-oss-120b-GGUF/tree/main) | gpt-oss-120b-MXFP4.gguf | 63.4 | Portable 120B reasoning option for a high-memory workstation. |
| [mistralai/NemoChonk-Nano-95B-A7B-Preview](https://huggingface.co/mistralai/NemoChonk-Nano-95B-A7B-Preview/tree/main) | Repo | 63.3 | Long-document and tool-use alternative. Preserve the [custom license and preview runtime notes](https://github.com/fishpen0/model-archive/blob/7c74384a964bc463f8fbb23357a559046e67c74d/batch-7.md). |
| [openai/gpt-oss-120b](https://huggingface.co/openai/gpt-oss-120b/tree/main) | Repo | 196 | Large reasoning reference. Kept the seven original shards and supporting files (65.28 GB), omitting root and Metal duplicates. |

### E. Optional flagship (510.00 GB)

| Repository | Selection | GB | Why keep it |
|---|---|---:|---|
| [deepseek-ai/DeepSeek-V4.1-Flash-1214](https://huggingface.co/deepseek-ai/DeepSeek-V4.1-Flash-1214/tree/main) | Repo | 510.0 | One large MIT-licensed reasoning and coding milestone. Last priority given cost and hardware. |
