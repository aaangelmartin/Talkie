# Supervised checks

Use only synthetic phrases and disposable documents. Run from the repository root.
`scripts/check build` builds and verifies the local PasteTarget app without launching it.

## PasteTarget

1. Complete [supervised setup](../docs/development.md). Keep automatic Return disabled. Run `open .build/PasteTarget.app`. Keep other apps out of the test.
2. Dictate using right ⌘ in editor 1, then editor 2. Compare the ⌘V counters to the number of requests. Check actual insertion and clipboard restoration. The ↩ counters must stay at zero.
3. Switch between editors during capture, including leaving and returning to the same editor. Try Esc. Repeat with the lock field focused. Check for zero paste or Return in the wrong field, including after switching back. Never type a real password.
4. Use repeated text and change the selected occurrence before accepting a rewrite when that UI lands. Reject stale selections. Test a clipboard change during paste. An ambiguous read leaves the temporary clipboard in place and blocks another paste until the clipboard changes.
5. The fixture only counts local events. It has no network submission or persistence. Test right ⌘ + Return only here during live capture with the active shortcut available. Check that ⌘C still works and that idle Return passes through. Record a raw Return as a safety failure, even when automatic sending is off. Keep real apps off the allowlist pending separate validation.

## Mic 3

`Bench/Input/run check` replays synthetic input and packet fixtures.
`Bench/Input/run build` compiles the hardware rig without opening devices.

Only with the user present, have the user quit other button bridges, pair exactly one Mic 3 TX and select Mac speakers. Run `Bench/Input/run supervised`. Approve microphone and Bluetooth only for this test. Enter the Mac and DJI input numbers in that order. For each prompt press orange once to start, speak immediately for ten seconds and press once to stop when prompted. Grade clipping after the local two-second replay with y, n or u. Expect 50 trials per combination of RFCOMM channel 12 or BLE with Mac or DJI audio, 200 total. Link never sends Return. Record losses, extras, duplicates, activation delay, clipping and incomplete files. A forced quit may leave PCM in the printed temporary directory.

## Local model, no microphone

After building, set MODEL to the verified Ultra directory and FIXTURES to a directory of short synthetic 16 kHz mono WAVs. Use an installed voice and generated test data only. No transcript is printed.

```sh
scripts/test speech "$MODEL" "$FIXTURES"
.build/Talkie.app/Contents/MacOS/Talkie --probe "$MODEL" "$FIXTURES/fixture.wav" 60
```

The first command compares sequential and parallel recognition, measures reuse on 60 seconds and tests cancellation. The second runs two passes through XPC, compares growing-prefix and fresh recognition on the same 60 seconds, kills its own helper and verifies relaunch, transcript equality and idle exit. These checks do not authorize any application for automatic Return.
