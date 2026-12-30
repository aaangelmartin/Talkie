# Talkie

**Push to type.** Press a key, speak and see text at your cursor on the Mac. Use a keyboard or optional DJI Mic 3 buttons. Private, lightweight and designed for Spanish with English technical terms.

Wave 0 provides a working foundation. Wave 1 is in progress. Parakeet Ultra was chosen using the [test phrases](test-phrases.md). See the [architecture](architecture.md) and [build plan](build-plan.md). A question mark indicates an open issue.

## Principles

1. **Never invent.** When uncertain, keep what was heard.
2. **Never lose dictation.** If paste fails, retain history and copy the text.
3. **Keep everything on the Mac.** Audio, text and context never go online.

## Controls

Right ⌘ provides the complete workflow without DJI. Hold to speak or tap for hands-free. See the [gesture rules](build-plan.md).

The optional DJI Mic 3 supports just two safe button gestures. Holding can power off or pair the microphone. Double-tapping link can change wireless mode.

| State | Orange | Link |
|---|---|---|
| Idle | Start dictation | Return only without pending work |
| Recording | Stop and paste | Stop, paste and send on request |

- The main risk is losing button events when recording over DJI Bluetooth. Test early using the four [architecture options](architecture.md).
- If insertion cannot be checked, request another link tap instead of pressing Return automatically.
- Orange also toggles internal microphone recording. Use that state to detect missed taps.
- The microphone stores one file per dictation. Preventing this over Bluetooth remains unresolved.
- Esc cancels. The user can control recording with DJI buttons while speaking into the Mac.

## Target workflow

1. Press to open the microphone, start the model and read context concurrently.
2. Play the cue only when actual audio has started arriving.
3. A small pill shows the audio level during speech. Red means an open microphone, green means ready and blue means a Bluetooth-connected DJI Mic 3.
4. Stop to recognize twice, with and without personal vocabulary, choosing the best parts of each.
5. Clean up the result, save history and paste. Target about 0.3 s, almost always under half a second.
6. Learn from corrections and release model memory after 60 s idle.

## Features

The comparison with Wispr Flow, Granola Voice Typing and ElevenAI (11.ai) informed this scope. A question mark means support was not found or was unclear.

| Feature | Wispr | Granola | ElevenAI | Talkie |
|---|---|---|---|---|
| Dictate into any app | Yes | Yes | Yes | **Phase 1** |
| Hands-free | Yes | Yes | ? | **Phase 1**, with DJI |
| Offline | ? | No | No | **Phase 1** |
| Cancel | Yes | Yes | ? | **Phase 1** |
| History and paste again | Yes | Yes | ? | **Phase 1** |
| Retry saved audio | ? | Yes, 24 h | ? | **Phase 1** |
| Personal vocabulary | Yes | Yes | Yes | **Phase 2** |
| Screen context | Yes | Yes | ? | **Phase 2** |
| Learn from corrections | Yes | Yes | ? | **Phase 2** |
| Remove fillers | Yes | Yes | Yes | **Phase 3** |
| Resolve “Tuesday, no, Thursday” | Yes | ? | ? | **Phase 3** |
| Lists and paragraphs | Yes | Yes | ? | **Phase 3** |
| Literal mode | Yes | ? | Yes | **Phase 3** |
| Code names like `getUserById` | Yes | Yes | ? | **Phase 3** |
| Per-app style | English only | Yes | ? | **Phase 3** |
| Snippets like “my email” | Yes | Yes | ? | **Phase 3** |
| Rewrite selected text by voice | Yes | ? | ? | **Phase 4** |
| Mixed languages | One per dictation | Yes | ? | ? |
| Whispers | Yes | ? | ? | ? |
| Meeting notes | Yes | Yes | Yes | **Phase 5**, later |
| Teams, sync and mobile | Yes | Yes | ? | No |

Voice commands only count when spoken alone, for example “borra eso”, “envíalo” or “nueva línea”. In a sentence, treat them as normal text.

## Safety and privacy

- Request microphone and Accessibility permissions, Bluetooth only when DJI is enabled. macOS may also ask for clipboard access.
- Delete audio after 24 hours. Users choose when to delete history.
- Only a button or explicit voice request can authorize Return.
- On an app change during recognition, keep the text in history and notify without pasting or sending.
- Never paste into password fields.

## Delivery and goals

v0.1.0 is a single public release covering phases 1 through 4. Phases indicate internal build order. Meetings come later. Target visible text within half a second, no damage in 300 normal phrases, ≤40 MB idle and about 700 MB during dictation.

## Stack

Swift for Apple Silicon and macOS 26+. No Electron, Rust or server in the app.

| Area | Technology |
|---|---|
| Menu bar and pill | AppKit |
| Settings and history | SwiftUI |
| DJI buttons | IOBluetooth or Bluetooth LE after device tests |
| Microphone | Core Audio target, provisional AVCaptureSession |
| Recognition | Parakeet Ultra through FluidAudio in an XPC helper |
| Context and paste | Accessibility, clipboard and CGEvent |
| Correction and cleanup | Custom Swift |
| Rewriting, phase 4 | Local Apple model via FoundationModels |
| History and vocabulary | Built-in SQLite |
| Build | Swift Package Manager and scripts without Xcode |

A local stable certificate created once should keep permissions across updates. The identity was imported, but signing failed with `errSecInternalComponent`. Current builds use ad hoc signing until a supervised test. Frictionless distribution to others requires an Apple developer account.

Apache 2.0. Preserve credits for any reused MIT code. The app defaults to English with live Spanish and system language options. Dictation language is independent.

## Future meetings

Record system audio and microphone separately through Core Audio. Distinguish the user from others by source. FluidAudio offers speaker separation for additional participants, still untested. Apple's local model may be too small for summaries. Try a larger local model or cloud only with explicit opt-in. Tell participants about recording.

From v0.1.0 support long audio and distinguish dictation from meetings in history to avoid a later redesign.

## Model choice

Measured on December 30, 2026 using 20 phrases recorded over DJI Bluetooth on an M5 Pro. The Mac was busy, hence ranges.

| | TinyASR | Apple | Parakeet Redux | Parakeet v3 | **Parakeet Ultra** | Qwen3-ASR 1.7B |
|---|---|---|---|---|---|---|
| Everyday Spanish | Poor | Very good | Good with odd errors | Very good | **Almost perfect** | Good |
| Technical terms | Poor | Average | Average | Good | **Very good** | Very good |
| Vocabulary helps | Barely | No | Somewhat | Yes | **Yes, a lot** | Yes |
| Download | 40 MB | System-managed | 213 MB | 461 MB | 603 MB | 2.35 GB |
| Loaded memory | ~130 MB | 7 MB in app plus separate process | ~140 MB (320 peak) | ~550 MB | ~700 MB | 3.5 GB peak |
| Load | 0.1 s | 0.1–0.3 s including first phrase | 1.5 s + 7 s for first phrase | 0.3 s | 0.3 s | Unmeasured |
| Per phrase | ~50 ms | 95–175 ms | 60–140 ms | 60–130 ms | 60–140 ms | 230–350 ms |

- Standalone benchmark unloads after inactivity and reloads in 0.2–0.45 s. The test program retained ~60 MB without the model versus 2 MB freshly launched. See [XPC measurements](architecture.md) for the actual helper.
- Prefer the Neural Engine. The GPU took almost 8 s on its first phrase.
- Add 0.3 s silence on each side. Without padding Parakeet v3 returned an empty phrase once.
- Apple's engine is an ultralight future alternative. Good Spanish, but it ignores vocabulary and hears “cómic” for “commit”.
- Known error “pásale el linter” → “pasle el Inter”. Correct only in a programming context.
- Model license CC BY 4.0 permits commercial use with attribution to Moondream and NVIDIA. FluidAudio uses Apache 2.0.
- Retraining requires a rentable NVIDIA GPU. Inference does not.

## Open questions

- Will Ultra hold up beyond 20 phrases and a single recording?
- Will screen context select the right short list?
- How variable is initial preparation after installation?
- How well does the Mac microphone recognize the user's voice compared with DJI?
- Do buttons still work when opening the DJI microphone changes Bluetooth mode?
- How long does microphone startup take and does it clip the first word?
- What can Claude, ChatGPT, editors and terminals expose for reading?
- Can users dictate full English sentences in Spanish without changing language?

## Reuse candidates

- **DJIMicKit** (MIT) reads Mic 3 orange presses over BLE.
- **MicPilot** (MIT) reads DJI buttons over Bluetooth. Preserve credits on reuse and close MicPilot during supervised Talkie button use.
- **TinyDictate** (GPL-3) is a reference. Copying its code would require publishing Talkie under that license.

## Sources

- Wispr Flow: [features](https://wisprflow.ai/features), [context](https://docs.wisprflow.ai/articles/4678293671-feature-context-awareness), [languages](https://docs.wisprflow.ai/articles/3191899797-use-flow-with-multiple-languages), [styles](https://docs.wisprflow.ai/articles/2368263928-how-to-setup-flow-styles)
- Granola: [Voice Typing](https://docs.granola.ai/help-center/voice-typing/intro)
- ElevenAI: [documentation](https://elevenlabs.io/docs/eleven-ai/overview)
- Parakeet Ultra: [original model](https://huggingface.co/moondream/parakeet-ultra), [Mac version](https://huggingface.co/FluidInference/parakeet-ultra-coreml)
- FluidAudio: [code](https://github.com/FluidInference/FluidAudio)
- TinyASR: [model and results](https://huggingface.co/TelegramMessenger/TinyASR)
