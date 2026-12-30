# Building v0.1.0 in one release

Claude and GPT-6.3 Astra agreed on the plan in two rounds. The user approved construction. Wave 0 is complete and wave 1 is in progress.

## Release scope

- Dictate into any app with the Mac microphone or another input. DJI is optional.
- Start and stop with the keyboard, DJI buttons or menu. Mix any control with any microphone.
- Personal vocabulary, on-screen context and learning from corrections.
- Cleanup of fillers, self-corrections such as “Tuesday, no, Thursday”, lists, numbers and code names. Include literal mode.
- Per-app style and snippets such as “my email”.
- Voice commands and voice editing of selected text.
- History, retry, crash recovery and 24-hour audio deletion.
- Onboarding, permissions, microphone test and settings.

Meetings are intentionally deferred. History and long audio should accommodate them later. The app defaults to English with live Spanish and system options, independent of dictation. Red means microphone open, green means ready and blue means a Bluetooth connection to DJI Mic 3.

## Controls

| Action | Mac only | With DJI |
|---|---|---|
| Microphone | Built-in or other connected input | DJI or Mac |
| Start and stop | Right ⌘ | Orange button or right ⌘ |
| Stop and send | Right ⌘ + Return | Link button |
| Bluetooth | Never used or requested | Only after enabling DJI in settings |

| Right ⌘ gesture | Result |
|---|---|
| Hold and talk | Stop on release |
| Tap under 250 ms | Hands-free, tap again to stop |
| Chord such as ⌘C | Preserve shortcut and discard provisional audio |
| Esc | Cancel |

The shortcut is configurable. Tune the provisional 250 ms threshold in the first session. Opening the microphone on key-down protects the first word but may briefly light the microphone indicator during right ⌘C. Try an 80 ms delay if distracting.

Idle link still means Return only with no pending dictations. Ignore events more than 1 s late or from a previous connection.

## Waves

| Wave | Owner | Work |
|---|---|---|
| 0. Foundation | Integrator (Astra) | Minimal signed app, real capture, helper and paste, coordinator, contracts, simulators and tests |
| 0b. With user, 20–30 min | Integrator and user | Permissions, right ⌘, Mac microphone, DJI and 20 phrases on both |
| 1. Parallel | Six owners | See below |
| 2. Integration | Integrator (Astra) | Voice rewriting, assembly and failure tests |
| 3. Cross-review | Claude Opus and Astra | Independent whole-system reviews |
| 4. Real use | Integrator and user | One day of use, corrections, measurements and publication |

| Wave 1 owner | Model | Folder | Acceptance |
|---|---|---|---|
| A. Speech | Astra | SpeechHelper | Parallel passes match sequential results, crash recovery and idle exit |
| B. Input | Astra | Capture, Triggers | Keep audio on disconnect or disk full, no Bluetooth without DJI |
| C. Destination | Astra | Destination | Zero sends or pastes to the wrong place in the test app |
| D. Language | Claude Opus | Language | Expected results on test phrases and traps |
| E. Interface | Claude Opus | Interface | All screens work even without permissions or a model. Start after design approval |
| F. Data | Integrator (Astra) | Persistence, App | Survive forced termination and purge after 24 hours |

Model assignments reflect engineering judgment. There are no comparative coding measurements here.

## Working rules

- Separate branches and checkouts from the same commit, changes limited to assigned folders and module tests.
- Only the integrator changes contracts, schema, Package.swift or packaging. Request changes with a reason and a failing test.
- Integrate in small buildable slices in order B, A, C, D, E.
- Benchmark alone without other builds. All commits use the repository owner's identity.
- Outside supervised sessions avoid private data, the user's voice and permissions. Keep the repository in English except translations and test data.

## Contracts

| Contract | Responsibility |
|---|---|
| Trigger | Translate keyboard, DJI or menu input into press, release, toggle, send and cancel |
| Recorder | Return a dictation file even if incomplete |
| Speech | Prepare the model and return both transcripts |
| Destination | Identify the field, read context, paste and report verification |
| TextEngine | Choose words and classify text, commands or rewrites |
| Store | Persist, recover and learn |
| Rewriter | Rewrite selected text |

The helper reads the same PCM file being recorded. XPC carries commands, file metadata and committed sample counts instead of audio buffers.

For voice rewriting, stop to see a proposal in the pill. Tap again to accept or press Esc to discard. Never write if the selection changed.

## Publication gates

Every gate must pass for v0.1.0.

| Gate | Requirement |
|---|---|
| Build | Clean build, tests and packaging |
| Identity | Valid signature and no repeated permission requests on update |
| States | 10,000 simulated sequences without duplicate delivery |
| Audio | First word, disconnection and recovery on Mac and DJI |
| Controls | Preserve ⌘C and other shortcuts, 50 DJI dictations or validated alternative |
| Safety | Zero incorrect sends, including app switches, passwords or sleep |
| Features | Entire scope above |
| Privacy | Offline after installation, no personal data in repository |
| Quality | Zero severe damage and published results with sample size |
| Performance | At most 500 ms for 95% of short phrases and 40 MB idle |
| Publication | Apache 2.0, credits, authorship and version 0.1.0 |

After two failures of one gate, stop, have the other model review it and simplify. Never silently lower the bar.

Collecting 530 reserved phrases takes longer than one afternoon. Publish provisional results with counts for v0.1.0 and enable automatic sending only in tested apps.

## Risks in order

1. Apps that prevent reading their contents.
2. Accidental right ⌘ activation.
3. Worse recognition on the Mac than DJI, still unmeasured with the user's voice.
4. Memory or first-word failures.
5. DJI buttons cutting out while recording through it.
6. Signing or helper issues.
7. Concurrency failures, less likely but most serious.
