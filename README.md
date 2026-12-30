<img src="assets/icon.svg" width="64" height="64" alt="">

# Talkie

Private, lightweight dictation for the Mac. Press a key, talk, and the text lands at your cursor.

> **Status: design.** There is no app to install yet. The first release will be v0.1.0.

## What it will do

- **Work in any app**, with the Mac's own microphone or any other. Hold right ⌘ to talk, or tap it for hands-free.
- **Stay on your Mac.** Audio, text and screen context never leave it.
- **Learn your words** from your vocabulary, your corrections and what is on screen.
- **Clean up speech:** fillers, self-corrections, lists, numbers and code names.
- **Use DJI Mic 3 buttons** to start, stop and send. Optional.

It is designed for Spanish mixed with English technical terms.

## Targets

| | Target |
|---|---|
| From your last tap to visible text | about 0.3 s, under 0.5 s for 95% of short phrases |
| Memory when idle | 40 MB or less |
| Memory while dictating | about 700 MB, released after 60 s |

These are design goals, not results.

## Design documents (in Spanish)

- [Plan](docs/plan.md): what it does and why
- [Architecture](docs/arquitectura.md): how it works, with measurements
- [Build plan](docs/construccion.md): how v0.1.0 gets built and what must pass before release
- [Test phrases](docs/frases.md)

## License

[Apache 2.0](LICENSE). The planned speech model, Parakeet Ultra, has its own license (CC BY 4.0).

Talkie is an independent project. It is not affiliated with DJI or with other products named Talkie.
