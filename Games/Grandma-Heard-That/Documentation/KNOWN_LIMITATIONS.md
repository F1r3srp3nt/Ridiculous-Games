# Known Limitations & Remaining Work — 0.1.0

## Must resolve before any external release
1. **Artwork rights.** The supplied Grandma key art is used as the app icon source and on
   the main menu. Usage rights are **not yet confirmed**. Do not publish (TestFlight, App
   Store, social, press) until they are. Because this GitHub repository is public, the art
   and everything derived from it are git-ignored; a fresh clone has no icons or menu art
   until the file is supplied locally (see `Assets/Art/README.md`). CI uses placeholder
   icons. The art also depicts a bat; in-game Grandma
   deliberately carries a slipper and never hits anyone — keep store art and gameplay
   consistent with the non-violent design.
2. **Icon master resolution.** The supplied image is 960 × 960; the 1024 px App Store icon
   is upscaled. Supply a ≥ 1024 px (ideally 2048 px) master and re-run
   `iOS/tools/generate_icons.py`.
3. **Bundle ID & Team ID.** `com.ridiculousinteractive.grandmaheardthat` is a placeholder;
   the Team ID is intentionally empty. Both need owner decisions.
4. **Nothing has run on Apple hardware.** No Xcode compile, simulator run, signing or
   device test has been done. See [TESTING.md](TESTING.md).

## Platform / technical
- **Microphone on iOS unverified**: the Play-and-Record session may route output to the
  earpiece instead of the speaker on some devices; confirm and, if needed, add a small
  native plugin to set `defaultToSpeaker` / query `recordPermission`.
- **Permission state is inferred** (no signal within 3 s ⇒ unavailable) rather than read
  from the OS. A native bridge would make the status exact.
- **Echo/bleed compensation is heuristic** (scaled master-bus level, calibratable). No real
  acoustic echo cancellation; loud speakers + sensitive mics may still self-trigger.
  Headphones are the most reliable setup — worth a tip in the UI.
- **Performance not profiled on devices.** The design is mobile-friendly (≈10 batched
  draw calls, no shadows, ≤ 9 omni lights, 60/30 FPS cap) but unmeasured.
- Rendering was verified only with the compatibility renderer under a software GPU; the
  Mobile renderer (used on iOS) was not visually checked.
- Android: no export preset or distribution (by design for this milestone).
- System font is used for UI text (rounded/heavy family when available); a bundled,
  licensed display font would make the look consistent across devices.

## Gameplay / content
- **Rounds 6–100 are design concepts only** ([ROUNDS.md](ROUNDS.md)); the game serves
  labelled Remix rounds in their place. Endless mode (101+) is also remixes.
- No human playtesting yet; balance is reasoned and locked by `test_balance_intent.gd`.
- Grandma's animation is procedural (no skeletal rig). Pathfinding is a hand-authored
  waypoint graph; new layouts need new waypoints.
- Audio was validated by measurement only — it needs a listening pass and mixing.
- Grandma's "voice" is synthesized gibberish with subtitles; no voice acting.
- No localisation (English only; strings are inline in scripts/data).
- Touch layout is untested on real screens/notches; safe-area insets are not yet applied.
- Accessibility: subtitles, volume sliders, mic-free play and simulation exist; no
  colour-blind review, remappable controls UI, or haptics yet.
- Portrait orientation is not supported; "portrait-friendly framing" is provided as the
  Shorts-safe 9:16 HUD column for vertical crops of landscape gameplay.

## Repository / process
- CI workflows have not run on GitHub yet (they will on the first push/PR). The macOS iOS
  workflow is manual-only and unverified.
- Engine pinned to Godot 4.3; upgrading needs a test + export pass.
