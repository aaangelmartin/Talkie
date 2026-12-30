# Developing Talkie

Use Apple Silicon, macOS 26+ and Command Line Tools with Swift 6.2+. Run commands from the repository root. SwiftPM needs network access on first use. Of the shipped processes only SpeechHelper links FluidAudio, with optional traits disabled.

```sh
scripts/check build
scripts/check states
scripts/check sign
scripts/check strings
scripts/check privacy
```

Build compiles release binaries, tests them and assembles `.build/Talkie.app`. States repeats 10,000 simulated sequences. Sign verifies both processes. For individual steps use `scripts/build`, `scripts/test`, `scripts/bundle` or `scripts/sign`. Tests use active release preconditions and require no XCTest, microphone, permissions or model. The default ad hoc signature checks integrity. Permission continuity requires a separate update test.

Strings compares English and Spanish keys. Privacy screens source files for suspicious names, binary content, personal paths and keys. Review text manually too. Neither check can establish that arbitrary prose is safe. Run all automated gates with `scripts/check`. The `release` subcommand deliberately blocks publication pending the remaining [gates](build-plan.md).

## Local probes without a microphone

```sh
app=.build/Talkie.app/Contents/MacOS/Talkie
"$app" --idle
"$app" --probe
"$app" --probe "$MODEL" "$WAV" 60
```

Use a compiled Parakeet Ultra directory and mono 16 kHz WAV. The first command measures idle memory with the shortcut disabled. The others use fixed text and local recognition respectively. Both kill their own helper, require a different PID and identical nonempty results, then wait for exit. The last argument sets idle seconds. No transcript is printed. Benchmark without concurrent builds.

## Supervised session

1. Create a signing identity once with `scripts/identity`. Existing identities are preserved. The development Mac already has one. Only with the user present, run `TALKIE_SIGN="Talkie Local Signing" scripts/sign` and review `scripts/check sign`. Stop if Keychain needs intervention. Leave system trust unchanged.
2. Run `scripts/model "$MODEL"` and `scripts/install`. The model is staged and verified against SHA-256 before registration. The installer refuses to overwrite an existing app.
3. Open Talkie. Grant microphone and Accessibility access in the welcome guide or the menu. Talkie notices them without reopening. Start in the [local PasteTarget fixture](../Bench/README.md), never in a live message. Test tapping right ⌘, tapping again, holding it, ⌘C, Esc, focus changes and right ⌘ with Return. Check the paste before manually sending.
4. Test the Mac microphone and then DJI as default input. Measure first-word retention and the 20 phrases on each. DJI is disabled by default. Use the [supervised button rig](../Bench/README.md).
5. Verify permission continuity on update with the same identity.

## Integration

See `Contracts/Contracts.swift`, v1.4 shortcut and language state in `Contracts/InterfaceState.swift`, XPC messages in `Contracts/Wire.swift` and simulators in `Harness/`. The integrator owns contracts, package, SQLite and scripts. Adapters live in separate folders. `Core/Coordinator.handle` takes monotonic milliseconds. Each capture has its own UUID. The host saves before notifying the coordinator. Focus loss invalidates earlier destinations. Stopping a capture chooses the focused field again.

Audio is 16 kHz mono little-endian Float32 PCM. Read only the committed prefix. Test with synthetic data. Under `~/Library/Application Support/Talkie`, SQLite uses WAL and migrates legacy records transactionally. Startup and periodic maintenance find orphan PCM for explicit retry and purge audio at 24 hours. History survives audio removal. The paste adapter restores the clipboard after verified insertion if it still owns the offer. Automatic sending is disabled by default. The app retries a failed transcription once from the same file.

Run `scripts/test language` for the text rules alone, about a second. Run `scripts/test language-contract` to check correction replay and `scripts/check terms` for the independent 95% held-out release gate. Never tune on held-out examples. With missing macOS word lists, the menu warns and offers a retry. CI reports skipped language rules in the job summary. Test that branch with `CI=true TALKIE_NO_WORDS=1 scripts/test`.

Schema 2 keeps every correction in insertion order. Schema 1 only retained surviving votes and blocked pairs. Migration imports those votes in row order, then one undo per block with a new UUID because the old database discarded its ID and timestamp. Old entries default to an empty edit list. Restore individual edits with `Revision(text: entry.text, edits: entry.edits).reverting(index)`.

## Interface

`scripts/tokens` writes `Interface/Design.swift` from `design/`: colours, type, spacing, and the gradients, shadows and tiles of every material. Run it after any design change. `scripts/check strings` fails if the file is stale or if a colour is typed by hand elsewhere in `Interface/`.

| File | Contents |
|---|---|
| `Materials`, `Controls` | Skin (one material), Case (body, brow and plate), lights, grille, keys, switch, segments, menu, field, meter |
| `Pill`, `Panels` | Pure `PillState`, pill and rewrite views, floating panel that never becomes key, VoiceOver announcements |
| `StatusIcon`, `MenuPanel` | Four icon states and the menu. A right click opens history, guide, credits and quit |
| `Settings`, `History`, `Onboarding`, `Windows` | Windows created on demand and released when closed |

`Contracts/Feedback.swift` turns session callbacks into what the pill says. The session itself is unchanged. The app replaces it when idle if a setting it reads at creation changes.

```sh
.build/release/Checks pill                 # on screen for 3 s: pill size, and clicks on pill and guide
.build/release/Checks clicks               # real clicks all over the guide and the pill; borrows the pointer
.build/release/Checks interface            # pill rules, window rules and wiring over simulators
.build/release/Checks snapshots <folder>   # every screen at 2x in both languages, nothing on screen
.build/Talkie.app/Contents/MacOS/Talkie --idle windows   # memory at rest and after drawing every window
```

Keep the snapshots out of the repository.

## Interface API v1.7

New in 1.7: `Preferences.askFirst` replaces `autoSend`: an explicit send needs one press unless the app is listed. Pressing both buttons of the microphone within 250 ms cancels, so text sent from it is never pasted earlier than that. `Intent.discard` is the spoken cancel. Actions `cancel` and `alwaysPill(Bool)`, `Preferences.alwaysPill`, `Workspace.tried` with the moves made in the guide, and the `press` tone, which answers a confirmed key before the microphone opens.

The host owns one `@MainActor @Observable Contracts.Workspace` through `Console.workspace`. Read it directly in SwiftUI or use Observation tracking. The host updates it on the main actor. Views send `workspace.perform(action)` and do not write device state.

| Member | Meaning |
|---|---|
| `status: String` | Localization key for the current message |
| `capture: CapturePhase`, `level: Float` | idle, opening, recording or closing and normalized input level. Always display an active capture, even when another job reports an error. |
| `queued: Int`, `delivery: DeliveryPhase`, `interrupted: Bool` | Pending count, idle/transcribing/pasting, incomplete audio |
| `devices: InterfaceState` | Microphones, triggers, DJI link, model progress with byte counts, shortcut availability and limited language support |
| `preferences: Preferences`, `loginApproval: Bool` | Saved settings and pending macOS login approval |
| `proposal: Proposal?` | Original and proposed text. When copyOnly is true, offer only copy and discard. |
| `history: [Entry]`, `recovered: [Audio]` | Most recent first and orphaned clips requiring explicit recovery |
| `notice: Notice?` | What just happened: pasted, sent, confirm, saved, cancelled, silence, disconnected and the errors |
| `started`, `levels`, `held`, `testing` | Start of the recording, last 18 bar heights, key down, microphone test |
| `practising`, `practice` | The welcome guide is taking the dictation, and its text |
| `terms`, `learned`, `apps`, `recovering` | Words, when each was learned, app names and the clip being recovered |
| `devices.grants` | Microphone, Accessibility and Bluetooth: unasked, denied or allowed |
| `perform: Sink<Action>` | talk, accept, discard, copy, send, download, pause, reloadLists, dismissNotice, onboarded, clearHistory, and actions with a value for each setting, word, app, permission, history entry and recovered clip |

`Entry.outcome` says whether a dictation was pasted and, if not, why. `Store` adds `terms`, `upsert`, `remove` and `clear`. Removing a word also outvotes the corrections that taught it, and clearing history deletes its audio.

Use `Harness.Preview.allCases` and `Preview.proposal.make()` on the main actor for screenshots. Each call creates an independent workspace with a no-op action sink. No app launch, live data or devices are needed.

Run `scripts/test rewrite-bench` separately on an Apple Intelligence Mac. It exercises only the 30 synthetic cases in the source tree. Exact equality is stricter than semantic equivalence. The session never applies a suggestion on generation. A fresh talk or link action accepts it, Esc discards it and a stale selection only offers copying.

`scripts/check privacy` scans app sources for network APIs outside the dedicated downloader and runs range and digest checks against a loopback fixture. The app only starts a transfer on an explicit download action. It uses ephemeral HTTPS GET requests for fixed model paths under FluidInference/parakeet-ultra-coreml on Hugging Face without cookies or stored credentials. Resume uses the existing partial files. A checked staging directory is renamed only after verification. The local test does not contact the publisher or validate CDN behavior.
