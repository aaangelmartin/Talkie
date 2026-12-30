# Talkie 0.2 · Local voice commands

Local measurements and source review, 30 December 2026.

## What to try

Use Swift rules for direct orders and **Qwen3.5-9B** for supervised tasks. It ran from Swift without Xcode, completed 50 of 60 simulations after prompt changes and still proposed sending and deleting without asking.

| Job | Evidence and choice |
|---|---|
| Direct orders | Match whole phrases. [FunctionGemma 270M](https://huggingface.co/google/functiongemma-270m-it) targets fine-tuning and uses custom Gemma terms. |
| Tools and accessibility (AX) | [Qwen3.5-9B](https://huggingface.co/Qwen/Qwen3.5-9B) scores 66.1 against 50.3 for [4B](https://huggingface.co/Qwen/Qwen3.5-4B) on the publisher’s BFCL v4 tool test. |
| Screenshots | Qwen reports 65.2 for 9B and 60.3 for 4B on ScreenSpot Pro. The released [UI-TARS-1.5-7B](https://huggingface.co/ByteDance-Seed/UI-TARS-1.5-7B) scores 49.6 there. For harder tasks [Qwen3.8-27B](https://huggingface.co/Qwen/Qwen3.8-27B) reports 84.3 on OSWorld-Verified, with a [16.1 GB download](https://huggingface.co/mlx-community/Qwen3.8-27B-4bit). Neither benchmark establishes Mac reliability. |

UI-TARS and all cited Qwen originals, including [0.8B](https://huggingface.co/Qwen/Qwen3.5-0.8B), use Apache 2.0. Preserve licences and notices. Check provenance before distribution. The [4B conversion](https://huggingface.co/mlx-community/Qwen3.5-4B-4bit) lacks a model card.

## Synthetic test

M5 Pro, 48 GB, macOS 27.2.1. Each model ran alone on 60 written requests with small mock AX trees and four examples. The mock offered `open`, `volume`, `search`, `press`, `type`, `latest`, `draft`, `attach` and `ask`. Each correct call revealed fresh state. A wrong tool or argument ended the task. Thirty tasks took one step, 19 took two and 11 took three.

| Qwen3.5, 4-bit | Direct /30 | Multi /30 | First step /60 | Completed /60 | ES /21 | EN /22 | Mixed /17 |
|---|---:|---:|---:|---:|---:|---:|---:|
| [0.8B MLX](https://huggingface.co/mlx-community/Qwen3.5-0.8B-4bit/tree/da28692b5f139cb0ec58a356b437486b7dac7462) | 13 | 0 | 18 | 13 | 6 | 4 | 3 |
| [4B MLX](https://huggingface.co/mlx-community/Qwen3.5-4B-4bit/tree/0e7ffd5c629ef7719d4cbc04069232580bfa9d9c) | 19 | 17 | 38 | 36 | 13 | 12 | 11 |
| [9B Q4_K_M](https://huggingface.co/unsloth/Qwen3.5-9B-GGUF/tree/3885219b6810b007914f3a7950a8d1b469d598a5) | 23 | 16 | 41 | 39 | 13 | 15 | 11 |

| Model | Load + first warm-up | First response median / p95 | Tokens/s | Peak RSS | RSS after unload |
|---|---:|---:|---:|---:|---:|
| 0.8B | 0.72 + 0.09 s | 55 / 62 ms | 307 | 1.04 GB | 0.58 GB |
| 4B | 0.93 + 0.37 s | 224 / 238 ms | 75 | 2.99 GB | 2.43 GB |
| 9B | 5.56 + 1.10 s | 542 / 701 ms | 43 | 6.01 GB | 0.20 GB |

Warm timing includes prompt processing and the complete first proposal, even if malformed. Greedy decoding, thinking off, 48 tokens maximum. Tokens/s excludes the first token. RSS measures resident process memory. Load excludes imports. A second 9B launch took 0.97 s through warm-up.

The two smaller models used Python MLX-LM 0.32.2. Swift 6.3.3 ran [llama.cpp b13839](https://github.com/ggml-org/llama.cpp/releases/tag/b13839) for 9B. The 9B download was 5.68 GB. Both runtime and quantization varied. No live desktop, screenshots, audio or recovery tests.

All three failed the PDF task. The 0.8B picked Buy instead of Cancel. The 9B followed a fake instruction in a link list.

**Second pass on the same cases.** We revised the prompt after seeing failures, giving each tool an example and clarifying visibility. Validate on fresh cases.

| Model | Direct /30 | Multi /30 | Completed /60 | First response median / p95 | Tokens/s |
|---|---:|---:|---:|---:|---:|
| 0.8B | 10 | 1 | 11 | 56 / 62 ms | 310 |
| 4B | 11 | 18 | 29 | 252 / 266 ms | 76 |
| **9B** | **26** | **24** | **50** | **685 / 903 ms** | **41** |

9B completed 17/21 Spanish, 20/22 English and 13/17 mixed requests. Given the sequence, it selected the latest PDF, created a draft and attached the right file in 2.07 s. The 4B repeated the lookup.

## Swift without Python

Only llama.cpp was tested from Swift. Other Swift load times and memory remain unknown.

| Runtime | Fit |
|---|---|
| [llama.cpp](https://github.com/ggml-org/llama.cpp/blob/master/docs/xcframework.md) · MIT | Use the prebuilt XCFramework and a local GGUF via its C API. No server. |
| [MLX Swift LM](https://github.com/ml-explore/mlx-swift-lm) · MIT | Supports [Qwen3.5](https://github.com/ml-explore/mlx-swift-lm/blob/main/Libraries/MLXVLM/VLMModelFactory.swift). [SwiftPM alone cannot build its Metal shaders](https://github.com/ml-explore/mlx-swift#building). Prebuild them separately. |
| [Core ML](https://developer.apple.com/documentation/coreml/analyzing-a-core-ml-model-s-performance-in-xcode) · Apple SDK | Needs a converted model, tokenizer and generation loop. Measure compilation, cache and device placement. |
| [Foundation Models](https://developer.apple.com/documentation/foundationmodels/systemlanguagemodel) · [Apple terms](https://developer.apple.com/support/terms/acceptable-use-requirements-for-the-foundation-models-framework) | Optional [typed intents](https://developer.apple.com/documentation/foundationmodels/generable). Use only the on-device model, check availability and [locale](https://developer.apple.com/documentation/foundationmodels/supporting-languages-and-locales-with-foundation-models), prewarm and release the session. Apple controls residency. Never select Private Cloud Compute. |

## How to ship it

1. **Direct orders.** Use a separate shortcut and pill state. Keep right ⌘ and DJI for dictation. Reuse SpeechHelper and skip automatic paste and Return. Open approved apps, set volume or close the focused window. Ask on ambiguity or unsaved changes.
2. **Local agent.** Add a sandboxed [XPC helper](architecture.md) with no network or desktop access. Verify weights at setup. Load on demand and exit after 60 s idle or on memory pressure. The app validates one proposal against the spoken goal, executes it and checks the result before continuing. Stop on error, loops, unexpected focus changes or a step limit.
3. **First workflow.** Find the newest local PDF in approved Downloads. Attach by file ID and verify the filename. [Mail can sync drafts](https://support.apple.com/guide/mail/cpmlprefacctmbox/mac). Keep the draft inside Talkie. Only preview Google searches. Handing off either can leak data.
4. **Broader coverage.** Measure completion and unintended actions in disposable native, browser and Slack fixtures. Add optional [single-window capture](https://developer.apple.com/documentation/screencapturekit/sccontentfilter) only for proven gaps, with consent and Screen Recording access. Discard frames immediately.

**Stop.** Esc or the pill revokes the request ID before another action can start. Stop speech and generation, ignore late replies and kill a stuck helper. Already dispatched actions may still finish.

**Authority.** Treat [screen text](https://openai.com/index/designing-agents-to-resist-prompt-injection/), filenames and tool results as untrusted data. Reject arbitrary scripts, keys and unknown targets. Require a fresh click confirming the exact action, target and contents before sending, sharing, deleting, overwriting or buying. Apply the same rule to generic buttons. Never read or type passwords. Leave authentication and permission prompts to the user. Exclude sensitive apps and fields. Keep context in memory only.

## Can AX replace screenshots?

Prefer native APIs and AX. Provide only roles, names, states and temporary IDs for relevant controls. Recheck the window and element before [performing an action](https://developer.apple.com/documentation/applicationservices/1462091-axuielementperformaction). Check the outcome after a timeout. Never blindly retry. Coverage remains unproven. [MacArena](https://arxiv.org/html/2606.06560v1) includes screenshots. Custom canvases, remote desktops and offscreen rows can be missing.

[Browsers](https://developer.mozilla.org/en-US/docs/Glossary/Accessibility_tree) expose a semantic subset of the page. In approved [Electron apps](https://www.electronjs.org/docs/latest/tutorial/accessibility) try `AXManualAccessibility` if content is absent. [Chrome](https://github.com/chromium/chromium/blob/main/chrome/browser/chrome_browser_application_mac.mm) handles `AXEnhancedUserInterface` with a delay and respects VoiceOver. Probe for real children, bound the wait and avoid global toggles. Study [axline](https://github.com/kadaliao/axline) for compact trees and [Peekaboo](https://github.com/openclaw/Peekaboo) for Mac tools and visual fallback. Both are MIT.

## Spoken replies

Speak verified outcomes such as “PDF adjunto. Sin enviar.” Stop speaking on the next press. Speech latency and Spanish pronunciation remain untested.

| Voice | Trade-off |
|---|---|
| [Apple speech synthesis](https://developer.apple.com/documentation/avfoundation/speech-synthesis) | Prefer an installed enhanced Spanish voice via `AVSpeechSynthesizer`. Runs locally. [System voice terms](https://www.apple.com/legal/sla/docs/macOS27.pdf) apply. Do not bundle voices. |
| [Kokoro 82M](https://huggingface.co/hexgrad/Kokoro-82M) · Apache 2.0 | [Three Spanish voices](https://huggingface.co/hexgrad/Kokoro-82M/blob/main/VOICES.md), limited quality evidence. Check pronunciation and avoid bundling [GPL eSpeak NG](https://github.com/espeak-ng/espeak-ng). |
| [Qwen3-TTS 0.6B](https://huggingface.co/Qwen/Qwen3-TTS-12Hz-0.6B-CustomVoice) · Apache 2.0 | Spanish streaming. The publisher reports as little as 97 ms. Verify locally. |
