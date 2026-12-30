<div align="center">

<img src="design/assets/Brand/banner.jpg" alt="Talkie. Push to type.">

<h1><img src="assets/icon.png" width="44" height="44" align="center" alt=""> Talkie</h1>

**Push to type.**

Private, lightweight dictation for the Mac. Press a key, talk, and the text lands at your cursor.

<a href="design/assets/Brand/intro.mp4"><img src="design/assets/Brand/intro.webp" alt="Your mic turns into a walkie-talkie for your Mac" width="100%"></a>

<sub><a href="design/assets/Brand/intro.mp4">Watch it with sound</a></sub>

</div>

> **In development.** [v0.1.0](https://github.com/aaangelmartin/Talkie/releases/tag/v0.1.0) works day to day on the author's Mac and v0.2.0 is under way. There is no download yet: build it from source. See [Development](docs/development.md).

## How it works

| | |
|---|---|
| ![Press.](design/assets/Brand/card-press.jpg) | ![Cleaned up for you.](design/assets/Brand/card-clean.jpg) |
| **Press and talk.** From the mic, the menu or a key. | **It tidies up.** "Thursday… no, Friday" becomes "Friday". |
| ![No mic? Press a key.](design/assets/Brand/card-key.jpg) | ![Nothing leaves your Mac.](design/assets/Brand/card-private.jpg) |
| **No mic needed.** Press right ⌘ and use the Mac's own. | **Private.** Speech becomes text on your Mac. |

![Talkie settings, menu and pill](design/assets/Brand/interface.jpg)

## What it will do

- **Work in any app**, with the Mac's own microphone or any other. Press right ⌘ to talk and press it again to stop.
- **Stay on your Mac.** Audio, text and screen context never leave it.
- **Learn your words** from your vocabulary, your corrections and what is on screen.
- **Clean up speech:** fillers, self-corrections, lists, numbers and code names.
- **Use DJI Mic 3 buttons** over Bluetooth: orange starts and stops, link sends what you wrote or cancels while you talk. Optional.

It is designed for Spanish mixed with English technical terms.

## Compatibility

| | |
|---|---|
| Mac | Apple silicon, macOS 26 or later |
| Microphone | The Mac's own, or any other that macOS lists |
| Keyboard | Right ⌘ |
| Buttons on the microphone | **Only DJI Mic 3**, paired with the Mac over Bluetooth. No receiver, and no other model for now |

## Targets

| | Target |
|---|---|
| From your last tap to visible text | about 0.3 s, under 0.5 s for 95% of short phrases |
| Memory when idle | 40 MB or less |
| Memory while dictating | about 700 MB, released after 60 s |

These are design goals, not results.

## Design documents

- [Plan](docs/plan.md): what it does and why
- [Architecture](docs/architecture.md): how it works, with measurements
- [Build plan](docs/build-plan.md): how v0.1.0 gets built and what must pass before release
- [Test phrases](docs/test-phrases.md)

## Design

![Two Talkie walkies](design/assets/Brand/walkies-studio.jpg)

The app is built from the same parts as the walkie in the picture. See the [design system](design/README.md).

## License

Made by [Ángel Martín](https://aaangelmartin.com). [Apache 2.0](LICENSE). The speech model, Parakeet Ultra, has its own license (CC BY 4.0).

Talkie is an independent project. It is not affiliated with DJI or with other products named Talkie.
