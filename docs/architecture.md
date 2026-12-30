# Architecture

The goal is accurate text with low latency and memory use. Four independent reports (two by Claude and two by GPT-6.3 Astra), a subsequent critical review by Astra and M5 Pro measurements informed the design. Wave 0 implements a minimal path. The sections below describe the target unless explicitly marked as implemented.

**[M]** measured, **[D]** documented or read in source, **[E]** estimated.

## Overview

```
 KEY ──► COORDINATOR ──► MICROPHONE (Core Audio) ──► disk
              │                                          │
              └──► CONTEXT (screen + project)            │
                          up to 30 words                 │
                               ▼                         ▼
                     SPEECH HELPER • Parakeet Ultra
                   parallel passes with and without words
                               ▼
                  MERGE ► CORRECT ► CLEAN ► HISTORY
                               ▼
                  CHECK DESTINATION ► PASTE
                         Return on request
```

## Two processes

| Process | Contents | Memory target |
|---|---|---|
| App | Menu, buttons, microphone, context, text, paste, history | Always ≤40 MB |
| XPC speech helper | Model only, starts on press, exits after 60 s idle | 90 MB plus ~640 MB on the Neural Engine while alive |

- Process exit is the only reliable way to return all memory. Unloading alone left 59–135 MB [M].
- Standalone benchmark startup took 0.15–0.33 s [M], hidden by the start of speech. Initial preparation after installation took 9–13 s [M]. Prepare during setup.
- A model failure leaves app and audio alive for retry.
- The initial fallback was one process if packaging, signing, interruption or memory release failed without Xcode. Wave 0 validated embedded XPC with ad hoc signing. Stable signing and permission continuity remain open.
- **Wave 0 [M].** Initial XPC model preparation took 22.05 s. With caches prepared, startup took 580 ms and one WAV took 152 ms. The idle app with shortcut disabled used 17.22 MB. The helper used 39.50 MB physical plus 636.72 MB neural after inference. Following SIGKILL a new PID returned identical nonempty text after 10.45 s and exited after 60.05 s idle. These are individual observations, not end-to-end percentiles.

## Modules

| Module | Contents | Rule |
|---|---|---|
| Core | Dictation state, with word selection, merging, correction and cleanup in Language | Test without opening the app or using macOS UI |
| App | UI, buttons, audio, context, paste and SQLite adapters | No model linked |
| SpeechHelper | Parakeet Ultra with reduced FluidAudio | Only component aware of the recognition engine |

Disabling synthesis, diarization and normalization with `traits: []` reduced the benchmark executable from 17.8 to 4.3 MB [M]. Pin the revision and verify model SHA-256 at setup.

## Controls and audio

Right ⌘, DJI and menu controls are independent of Mac, DJI or other inputs. No Bluetooth without DJI.

The biggest uncertainty is the DJI itself. Opening the DJI Mic Mini over Bluetooth interrupts buttons [D]. Test Mic 3 first in this order.

| Option | Buttons | Audio | Benefit | Risk |
|---|---|---|---|---|
| A | RFCOMM channel 12 | DJI Bluetooth microphone | Simplest | Buttons may drop |
| B | Bluetooth LE | DJI Bluetooth microphone | DJIMicKit (MIT) verified Mic 3 [D] | Recording untested, link button undocumented |
| C | RFCOMM | Same channel | 48 kHz on Mic Mini with uninterrupted buttons [D] | Mic 3 format differs, audio presence unknown |
| D | RFCOMM | Mac microphone | Already works with this microphone | Worse at distance |

Never use channels 10 or 11. They locked up a Mic Mini [D]. Play feedback on the Mac, never on DJI. A keyboard shortcut or the pill must always stop recording if a button goes missing. Red means an open microphone, green means ready and blue means a Bluetooth-connected DJI Mic 3.

Target direct Core Audio on the selected input. Query its real format. The audio thread only copies samples. Convert off-thread to **16 kHz mono little-endian Float32 PCM** and write every 250 ms. Wave 1 replaces the provisional AVCaptureSession path with input-only HAL capture. XPC reads only confirmed samples from this file. Preserve captured material and suppress sending on disk full, missing samples or input changes. Sound the cue once real audio arrives. Losing 150 ms can erase opening words like “Crea” or “Busca” [M]. Never conceal an open microphone.

## State model

A new dictation must not overwrite an older one.

- Single capture: idle → opening → recording → closing.
- Ordered delivery queue: transcribing → pasting → finished.

Each dictation owns its destination, send authorization and cancellation.

| Event | Response |
|---|---|
| Second orange press in first 300 ms | Cancel |
| Repeated link within 400 ms | Ignore |
| Orange during transcription | Start another capture, deliver in order |
| Link during transcription | Mark the latest completed capture for sending if none is recording |
| Link while recording | Stop that capture and mark it for sending |
| Esc | Discard current recording or otherwise the newest queued item |
| Microphone disconnects | Transcribe what was captured and never send |
| App or field changes | Permanently disable automatic paste and send for that dictation, even on return. Save history and notify |
| Mac sleeps | Likewise, save without pasting on wake |

Starting another dictation never cancels earlier ones. Esc cancels explicitly. Losing the destination cancels automatic delivery.

## Audio to text

1. **Level.** Boost very quiet speech. At −30 dB, 14 of 20 phrases failed. Matching levels recovered nearly all [M].
2. **Silence.** Pad both ends by 0.3 s. Both 0.1 and 0.5 s performed worse [M].
3. **Parallel passes.** One baseline and one personalized pass took 84 ms together versus 48 ms for one [M]. Text comparisons used sequential runs. Wave 1 compared both modes on a synthetic fixture. Verify on a representative corpus before release. Without eligible terms only the baseline runs.
4. **Merge.** Baseline wins. The second pass may supply only a listed word that sounds similar. Replace only that word, preserving its neighbors. Protect negations, figures and commands immediately. The prototype replaced whole spans and could erase “no”. On 20 phrases and 24 traps it recovered Supabase, merge and refactor and rejected observed harmful edits [M]. The same examples were used for tuning. README still needs its spoken form “ridmi”.
5. **Phonetic correction.** Preserve valid Spanish words like “el Inter”, “línea” and “Jason”. This may leave “pásale el linter” wrong until corrected and learned.
6. **Rule-based cleanup.** Remove “eh” and repetitions, resolve “el martes, no, perdona, el jueves”, format numbers. Protect negations, figures, paths, commands and quotations.
   - **Names** (`Brands.swift`). Well-known products get their official spelling, including split forms such as “chat gpt”. The spelling in the user's words wins. Ordinary words like “slack” or “cursor” need evidence around them, such as “en Slack” or a series with another product.
   - **Layout** (`Layout.swift`). Spoken numbers, bullets and options become lists with three items, or two if announced. An announced series becomes bullets only if the count matches and every item has three words or more. “Nueva línea”, “nuevo párrafo” and “punto y aparte” work only between pauses. From 80 words and 6 sentences, a clear change of topic starts a paragraph. Terminals always stay on one line. One list is one edit, so undoing it also undoes the corrections inside.
7. **Preserve the original** so every edit is reversible.

Above 15 s, start processing during speech without showing partial text. Use one unprompted pass followed by correction. One minute needed 91 ms after stopping versus 441 ms with identical text [M]. FluidAudio cannot stream ahead with custom vocabulary [D], so early terms in longer speech may fare worse. Limit dictation to 5 minutes.

## Choosing 30 words

Select during speech from an in-memory index. Stop at 30 without padding the list. Irrelevant words harm accuracy [M].

| Source | Points | Cap |
|---|---|---|
| Selection or near cursor | 5 | 10 |
| Personal vocabulary by frequency and recency | 4 | 12 |
| Rest of window | 2 | 6 |
| Authorized project files and names | 2 | 6 |
| Technical list, coding only | 1 | 6 |

Allow 40 ms to read screen context, then fall back to personal vocabulary. Electron apps such as Claude or Slack require Accessibility activation in advance. It takes 2 s [D] and can affect performance. Activate only on entering an approved app. Never read passwords or excluded apps. Forget context at completion.

A similar single-word correction counts as one vote. Two distinct dictations promote the pair. Undo removes votes and blocks the pair.

## Paste and history

1. Save text to SQLite **before** pasting.
2. Recheck the app and field.
3. Paste with ⌘V. Restore the clipboard only after the app reads it and only if nobody changed it.
4. Send Return only on request and after observing insertion in that field. Posting ⌘V proves nothing about insertion [D].

If verification is unavailable, leave the paste in place, give the clipboard back shortly after the app read it and let the next dictation through. Only when the user asked to send, ask for another link tap in the pill. The destination is the field focused when the user stops, not when they start. Losing it after that blocks the paste. Never press Return with empty text or an uncertain destination. macOS may require clipboard read permission [D]. Without it, paste without restoring. The integrated adapter requires both a provider read and an exact field-state match before restoring. A Return the user asked for follows the text at once, unless that app is set to ask first. Terminals cannot show what they received, so there it follows a short wait after they read the text. A physical link press with no capture or queued work independently presses Return in the current nonsecure, nonexcluded field. It needs no paste receipt. Accept only current-connection events under one second old and at least 400 ms apart. During a live session an active tap consumes handled Return and Esc. If unavailable, disable the send shortcut for that session and show a warning. At rest the keyboard observer only listens.

After a crash, recover audio on restart without automatic paste or send. Delete audio at 24 hours. The WAL store keeps history and finds complete Float32 samples even when the last sample was interrupted.

## Latency budget

From stop press to visible text for phrases of up to 15 seconds.

| Stage | Typical | p95 | Basis |
|---|---|---|---|
| Button arrives | 30 ms | 60 ms | [E] |
| Speech queue | 100 ms | 130 ms | Design |
| Two passes | 85 ms | 140 ms | [M] 84 and 98, plus margin |
| Merge, correction and cleanup | 10 ms | 25 ms | [E] |
| Save, check and paste | 20 ms | 60 ms | [E] |
| Target app draws | 30 ms | 100 ms | [E] |
| **Total** | **~275 ms** | **≤500 ms** | |

## Benchmark

The 20 phrases are a smoke test. Keep tuning data (~300 recordings) separate from the release-only holdout of 300 ordinary, 100 traps, 100 with terminology and 30 silent samples. Include whispers and noise. Collect gradually from authorized daily use on the Mac. Until complete, thresholds are provisional and automatic send is enabled app by app after testing. Always let the app select real lists without manual curation.

| Release blocker on holdout | Limit |
|---|---|
| Damage to ordinary phrases | More than 0 of 300 |
| Changed traps | More than 1 of 100 |
| Correct terms | Below 95% |
| Changed negation or figure | 1 |
| Text without speech | 1 |
| p95 until visible | Over 500 ms |

## Decisions where reviewers disagreed

| Topic | Options | Decision |
|---|---|---|
| Passes | One (Astra), two (Claude) | Two cost 36 ms extra and avoid damage from the list. Revert to one if benchmarks disagree |
| Processes | One (Astra), two (Claude) | Two after packaging validation because the model retains memory in-process |
| Audio | AVAudioEngine (Astra), Core Audio (Claude) | Core Audio selects input without changing output |
| Paste | Accessibility first (Astra), ⌘V (Claude) | ⌘V because some apps accept the other method without writing |
| Unload | 60 s (Astra), 5 min (Claude) | 60 s, based on unobtrusive benchmark reload |

Rejected always-on recording, partial text, character-by-character typing, screenshots, a default language model and an always-loaded speech model.
