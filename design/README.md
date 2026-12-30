Talkie is a small, very well-made device: a matte graphite walkie with a black screen, an orange talk button and two lights. The app is not a picture of it. It is the same device, made of the same parts and the same materials, opened up on the screen.

## Principles

1. **An object, not a toy.** Compact, matte, precise. Never retro, never a cartoon.
2. **Red means it hears you.** `rec` is on while the microphone is open and off when it closes. Nothing else uses it.
3. **The screen tells the truth.** If the bars move, your voice is coming in. If it says "Pasted", it is pasted.
4. **Out of the way.** The pill appears, informs and leaves. It never takes focus.
5. **Light to look at, light to run.** System font, drawn shapes and motion under 0.2 s.

## Materials

Every window is built from the parts of the walkie, in this order from the outside in:

1. **Body.** `body` with the grain tile and a lit top edge (`shadow-body`). It is the frame and the cap of a window.
2. **Cap.** The top strip. Lights live in its corners, recording on the left and status on the right, with the name Talkie between them. Windows with macOS buttons put those on the left and keep only the status light. The buttons light up while the window is active, close in `talk` and the others in `ink`, and go dark when it is not.
3. **Brow.** Where the cap meets the plate: a `groove` line with a light line above it that curves down at both corners. It is the signature of the front of the walkie; every window has it.
4. **Plate.** `plate`, smoked, with the same grain. Content sits here.
5. **Glass.** Screens set into the plate: status, fields, menus, suggestions. `glass` with `shadow-glass`.
6. **Rubber.** Keys in their gasket: `rubber` with `shadow-key`. Pressed, they sink (`shadow-pressed`).
7. **Pebble.** The grain of the back plate, for sidebars only.
8. **Grille.** Four rows of elongated holes, always as wide as the screen above it. One per window at most.

- Light always comes from above, softly. No other gradients, no glow except the lights.
- Grain is felt, not seen: if you notice it while reading, it is too strong.
- Rows are split by a `groove` line and a light line below it, never by grey borders.
- Grain and pebble are two tiny tiles (about 3 KB each) repeated by the GPU. They cost almost no memory.

## Image

- Our own 3D walkies, with the exact proportions of a DJI Mic 3: almost square, a smoked front from edge to edge, a large screen, and a grille as wide as the screen.
- No lettering, logo or battery icons on the 3D device or its screen. The name appears only on the cap of the interface.
- Studio light: pale grey, black, or the brand orange. Soft shadow and a lot of air. No people or effects.
- The background is the walkie itself: grain, the brow line across the top and the grille at the bottom, in `talk`, graphite or pale grey. No radio waves or rings.
- Sound in films comes from the device: key taps, relays, radio static, a low bass. No bells or chimes.
- One image per page is enough. Inside the app, only in onboarding.
- Inspired by the finish of DJI microphones, but a different object. Never use their logo or imply it is theirs.

## Name and line

- **Talkie**, always with a capital T.
- Line: **Push to type.** In Spanish: **Pulsa. Habla. Escrito.**

## Language

- The app, the repository and this system are in English. The app also speaks Spanish, with a switch in settings.
- The interface language and the language you dictate in are two different things. Never tie them together.
- Every string exists in both languages before it ships. See the Copy page.

## Voice

- Short sentences that start with a verb: "Press the key and say something."
- In the pill, three words or fewer when possible: "Listening", "One moment…", "Pasted".
- Errors say what happened and where your text is: "Mic disconnected · saved".
- No exclamation marks, no emoji and no radio jokes: never "over and out".

| Yes | No |
|---|---|
| Saved to history | Text insertion error |
| I didn't hear you | Insufficient audio detected |
| To type where your cursor is | Accessibility permission required |

## Colour

- **One look: graphite.** The app is the same in light and dark mode, because an object does not change colour with the wallpaper. It follows Increase Contrast and Reduce Transparency.
- Text is `ink` and `ink-soft` on every material.
- `talk` is the orange of the talk button, `#E95211`, measured on DJI's own studio photos. It marks the one key you press to act: a slot, never a filled button. As a field it appears only in the app icon and in onboarding.
- `rec` is the open microphone, `ready` is ready, `link` is a DJI over Bluetooth. They exist only as lights and as the recording dot.
- `danger` always comes with a word or an icon. No state depends on colour alone.

## Type

- **Interface:** the system font (San Francisco) in `title`, `heading`, `body`, `body-strong` and `caption`. It weighs nothing and respects macOS settings.
- **Brand:** Red Hat Display ExtraBold, only in `wordmark` and `headline`. 14 KB, under the open OFL licence.
- Screens use `glass-text` and `glass-time`, with tabular figures so the time does not jump.

## Shape

- **Corners are concentric.** Inner radius = outer radius − margin, always. A window is `radius-case` (26): 10 px inside it, `radius-glass` (16); 14 px inside it, `radius-inset` (12). The pill is `radius-pill` (17), a quarter of its height as on the walkie: 5 px inside, `radius-inset` (12).
- If the subtraction gives less than 7, use `radius-key`. Screens are rounded rectangles, never capsules. Only lights, switches and the talk key are capsules.
- Use continuous corners everywhere (`.continuous` in SwiftUI and AppKit), except capsules.
- The brow has the same radius as the window it belongs to.
- Only the pill, the menu and windows float, with `shadow-float`.
- Margins repeat: what sits in a plate shares its left and right edge, like the screen and the grille.

## Motion and sound

- `dur-press` when pressing, `dur-swap` between states, `dur-show` coming and going.
- The meter draws at most 12 times a second and stops when nobody sees it.
- With Reduce Motion, the pill appears in place and the bars change without animation.
- Five short sounds, all optional. They are key contacts and radio static, like the walkie. No notes.

## Icons

The app uses medium-weight SF Symbols: `mic`, `checkmark`, `return`, `xmark`, `clock`, `book`, `gearshape`, `doc.on.doc`, `arrow.uturn.backward` and `exclamationmark.triangle`. The ones in these previews are hand-drawn equivalents. The walkie silhouette is the brand, never an icon for something else.

## Accessibility

- Text at 4.5:1 on every material, and 3:1 for lights and control outlines.
- Visible focus in `focus`, 2 px, with a 2 px gap.
- With Increase Contrast, grain disappears and `edge` outlines every control.
- Everything works from the keyboard, and every change of state is announced to VoiceOver.

## Building it in Swift

Colours live in one file generated from `tokens.json`; nobody writes a colour by hand. Each material is one reusable view: body, plate, glass, key, light, grille. The pill and the menu are AppKit; settings and onboarding, SwiftUI. Materials are drawn with layers and the two tiles; renders load only in onboarding and are released when it closes. Standard window buttons, keyboard focus and accessibility stay native under the skin.

