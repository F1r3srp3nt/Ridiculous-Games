# Grandma Heard That!

*A Ridiculous Interactive game — a Hakmi Capital Group production.*

It's the middle of the night. Grandma is asleep. You need a cookie. And a chocolate milk.
And your confiscated phone. And a microwaved burrito. **Don't wake Grandma** — she hears
everything, *including you*: your real-life laughs and screams go through the microphone
straight into her ears. Get caught and it's straight to bed.

A free, ad-free 3D horror-comedy stealth game built for reactions, livestreams and clips.

![Studio splash](Documentation/screenshots/00_splash.jpg)

| | |
|---|---|
| ![Bedroom](Documentation/screenshots/05_bedroom_grandma_sleeping.jpg) | ![Chase](Documentation/screenshots/09_chase.jpg) |
| ![Hallway](Documentation/screenshots/04_hallway_creaky.jpg) | ![Busted](Documentation/screenshots/11_game_over.jpg) |

*(Frames rendered headlessly with Godot's compatibility renderer on a software GPU; the
shipping renderer on iOS is the Mobile renderer.)*

## Status — version 0.1.0 (vertical slice)

| Milestone requirement | State |
|---|---|
| Enter and navigate the house (8 spaces incl. stairs + basement) | ✅ built, integration-tested |
| Grandma sleeps, investigates, searches, chases, returns to sleep | ✅ built, integration-tested |
| Microphone input or simulated noise affects gameplay | ✅ built; real-mic path tested only via a fake backend and simulation (see limitations) |
| First five objectives playable | ✅ all five completed by automated tests |
| Hide, fail, restart, progress | ✅ |
| Supplied icon integrated into iOS configuration | ✅ pipeline + export preset; verified with the real art locally. The art itself is **kept out of this public repo** until rights are confirmed — see [Assets/Art/README.md](Assets/Art/README.md) |
| Local progress saved | ✅ atomic JSON save with backup |
| Automated tests and available build validation executed | ✅ 97/97 tests; Xcode-project export; screenshots |
| Known limitations documented | ✅ [KNOWN_LIMITATIONS.md](Documentation/KNOWN_LIMITATIONS.md) |

Rounds 6–100 are **designed, not built** ([ROUNDS.md](Documentation/ROUNDS.md)). Until they
exist, rounds 6+ are clearly labelled *Remix* rounds (the five authored objectives at the
difficulty of that round number), and rounds 101+ are *Endless*.

## How to play

| Action | Touch | Keyboard / mouse | Gamepad |
|---|---|---|---|
| Move | left half: floating joystick | WASD / arrows | left stick |
| Look | drag right half | mouse | right stick |
| Grab / use / hide | **GRAB** | E, Space, left click | A |
| Sneak (quiet, slower, harder to see) | **SNEAK** (toggle) | hold Ctrl/C, toggle Q | LB (hold) / B (toggle) |
| Run (loud!) | **RUN** (hold) | Shift | RB |
| Phone flashlight (Grandma sees you further) | **LIGHT** | F | Y |
| Pause | **II** | Esc / P | Start |
| Instant restart | — | R | Back |
| Debug: simulate a scream | **SCREAM (sim)** (if enabled) | hold M | — |

Tips: creaky boards are far quieter when sneaking · hiding spots only protect you if
Grandma didn't see you climb in — and if you don't giggle · screaming during a chase
makes her *faster*.

## The five rounds

1. **The Cookie Heist** — steal one cookie, back to the blanket fort.
2. **Fridge Raid** — open the whoopee-cushion-sealed fridge, grab chocolate milk, close it
   before the door alarm.
3. **The Floor Is Lava (Loud Lava)** — cross the creaky hallway for your toy robot.
4. **Confiscated** — take your phone from Grandma's nightstand before it rings.
5. **The Burrito Protocol** — microwave a burrito and stop it in the green window before
   the BEEP (or it explodes and you start over).

## Streamer features

No ads · no purchases · no account · no pop-ups · original music and SFX only ·
separate music / SFX / voice volumes · instant restarts · big round counter ·
**reaction meter** (your mic level on screen) · **Shorts-safe HUD** (keeps the whole HUD in
a centred 9:16 column for vertical crops) with optional crop guides · HUD scale ·
subtitles for Grandma · a game-over screen that says exactly *what woke her up* —
including "your voice (microphone)". A local `StreamerMoments` hub emits clip-worthy
events (caught, mic spikes, chase start, sleep gags) for future, optional integrations.

## Run it

```bash
# Godot 4.3-stable on PATH as `godot`
godot --path Games/Grandma-Heard-That/Game            # play on desktop
Games/Grandma-Heard-That/Tests/run_tests.sh           # all tests, headless
```

Full instructions (including iOS): [BUILD.md](Documentation/BUILD.md).

## Documentation

- [Implementation plan](Documentation/IMPLEMENTATION_PLAN.md)
- [Architecture & decisions](Documentation/ARCHITECTURE.md)
- [Rounds 1–100 & endless mode](Documentation/ROUNDS.md)
- [Microphone & privacy](Documentation/MICROPHONE_PRIVACY.md)
- [Build instructions](Documentation/BUILD.md)
- [Testing & results](Documentation/TESTING.md)
- [Known limitations & remaining work](Documentation/KNOWN_LIMITATIONS.md)
- [Changelog](Documentation/CHANGELOG.md)

## Folder guide

```
Game/                 Godot project
  scripts/core/       pure logic (awareness, hearing, difficulty, rounds, objectives, session, save)
  scripts/actors/     player, Grandma controller + procedural rig, waypoint graph
  scripts/world/      house builder, doors, hiding spots, props (jar, fridge, microwave, phone)
  scripts/ui/         splash, menu, settings, mic consent & calibration, HUD, touch, overlays
  scripts/game/       the round orchestrator (Game)
  scripts/autoload/   App (state/save/settings/mic) and Audio (buses, 3D sound, music)
  shared/             vendored copies of /Shared modules (do not edit here)
  data/               rounds.json, tuning.json, voice_lines.json — edit these to add/tune content
  assets/             art, icons, original procedural audio
iOS/                  icon generator, Xcode export script, AppIcon.appiconset
Android/              future port notes
Assets/               source artwork, audio generator (synth_audio.py)
Tests/                headless runner + unit/integration tests
```
