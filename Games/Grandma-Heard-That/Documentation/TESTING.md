# Testing & Results

## How tests run

`Tests/run_tests.sh` imports the project headlessly and runs `Tests/run_tests.gd`, a small
dependency-free runner (no addons) that discovers `Tests/unit/test_*.gd` and
`Tests/integration/test_*.gd`, runs every `test_*` method (coroutines allowed), prints
PASS/FAIL, writes JUnit XML and exits non-zero on failure. Godot runs with
`--fixed-fps 60` so physics-driven integration tests are deterministic. Tests live outside
`Game/` and are never exported.

Integration tests use an isolated save file (`user://test_tmp/…`), never a player's save.

## Results — milestone 0.1.0 (run in this development session)

Environment: Linux x86_64 container, Godot **4.3.stable.official.77dcf97d8**, headless.

```
Tests: 97   Passed: 97   Failed: 0   (3.2s)
```

| File | Tests | Covers |
|---|---|---|
| `unit/test_awareness_model.gd` | 17 | every state transition, dampened sleeping hearing, sight→chase, lose sight→search at last-seen, re-investigation from search/return, mic chase boost capped & decaying, reset |
| `unit/test_mic_noise_processor.gd` | 14 | silence, fast scream detection, decay, configurable threshold, sensitivity, dB mapping, background-noise compensation (learns fans, not screams), fast floor fall, game-audio bleed compensation, RMS maths, calibration result maths and dead-mic detection |
| `unit/test_microphone_monitor.gd` | 10 | no capture without consent, activation, **permission-denied fallback**, backend refusal, device dropout, background stop / foreground resume, disable, loud input, simulation in any status, retry after denial |
| `unit/test_difficulty_and_hearing.gd` | 8 | round 1/100 values, monotonic curves, endless growth with caps, endless flag, late-game mic boost outpaces sprint, falloff/occlusion/voice/other-floor |
| `unit/test_rounds_and_objectives.gd` | 10 | five authored rounds in order, valid steps, remix labelling, endless after 100, in-order completion, fridge must be closed, burrito rewind, too-early stop, all five completable from data, a brand-new data-only round |
| `unit/test_save_and_session.gd` | 11 | **save & restore** round-trip, defaults, corrupt file → backup, v0 migration, unknown keys ignored, best times, progression & personal best, **restart resets round state**, no double caught/clear, intro time not counted, streamer options + 9:16 framing |
| `unit/test_balance_intent.gd` | 9 | design intent against real tuning: beep wakes her, sneaky cookie doesn't, creaky floor walked vs sneaked, phone ring, scream from kitchen < 3 s, ambient room tone free, fridge alarm |
| `integration/test_game_flow.gd` | 18 | real Game scene with physics: all rooms/props/hiding spots present, **every room reachable** by Grandma, player walks down the stairs to the basement, Grandma wakes → walks to a kitchen noise (barging her door) → searches, returns to bed and sleeps, chase → caught → game-over screen → **instant restart** resets everything, **all five rounds completed through world objects**, creaky floor walk vs sneak, phone rings if you dawdle, microwave beep rewind + cold stop + hot stop, hidden player invisible until a mic giggle compromises the wardrobe → caught, **mic noise wakes her and boosts chase speed**, **fully playable with the microphone unavailable**, pause freezes time, remix round difficulty |

### Bugs the tests found during development (all fixed)
- A steady background noise registered as "loud" forever (floor tracker redesigned to
  minimum statistics).
- Grandma froze in place when a continuous sound came from inside a hiding spot
  (re-planned every frame toward an unreachable point).
- The "what woke her up" blame was always empty (signal fired before the source was set).
- Kitchen sounds — including the microwave BEEP — barely reached the bedroom
  (inverse-square falloff); walking the creaky floor didn't quite wake her; a phone ringing
  next to her took > 3 s. Rebalanced and locked in by `test_balance_intent.gd`.

## Other validation performed
- **Every script parse/compile-checked** headlessly (0 errors).
- **Main scene smoke run**: 400 frames headless from boot (splash → menu) with no script
  errors.
- **Rendered screenshots** with a real renderer (Godot compatibility/OpenGL renderer on
  Mesa llvmpipe under Xvfb): splash, menu, round intro, five rooms, chase, game over. This
  caught and fixed three UI layout bugs (black menu, empty modal panels, oversized HUD
  panels). Selected frames are in `Documentation/screenshots/`.
- **iOS Xcode project export** via `iOS/tools/export_xcode_project.sh` on Linux with the
  official 4.3 iOS template: succeeded. Verified in the output: `NSMicrophoneUsageDescription`,
  landscape orientations, bundle ID, version 0.1.0, iOS 14.0 deployment target, all icons
  (RGB, no alpha, generated from the real artwork locally) in `Images.xcassets`, and the JSON data inside the `.pck`.
- **Exported `.pck` boots** headlessly on Linux for 300 frames without script errors.
- **Art-free checkout** (exactly what CI and a fresh clone see, artwork absent): all 97
  tests pass, the game boots without errors, and the Xcode export succeeds with
  auto-generated placeholder icons.
- **CI workflow YAML** parses; its shell steps (sync check, JSON validation, icon checks)
  were dry-run locally.

## Not performed (do not assume these work until done)
- ❌ Compiling the Xcode project (needs macOS/Xcode) — the macOS workflow is configured
  but has **never run**.
- ❌ Code signing, archiving, TestFlight/App Store anything.
- ❌ iOS Simulator execution.
- ❌ Physical iPhone/iPad testing: touch feel, performance, battery, thermal, audio
  routing, the real microphone permission flow and real-mic capture levels.
- ❌ Real microphone capture on any platform (the container has no audio input; the
  Godot capture backend is exercised only up to "unavailable → fallback").
- ❌ Listening to the generated audio (verified by measurements and spectrograms only).
- ❌ GitHub Actions runs (workflows are committed; first runs happen on push/PR).
- ❌ Human playtesting for fun/balance — numbers are reasoned and test-locked, not
  playtested.

## Known noise in headless logs
Under the headless *dummy* renderer, Godot 4.3 prints `ERROR: Parameter "m" is null
(mesh_get_surface_count)` when mesh nodes are freed (test teardown frees the whole house
after each integration test, ~1,400 lines per run). It does not occur during play or with
a real renderer, and does not affect results. Likewise "ObjectDB instances leaked at exit"
comes from static UI theme/font caches at process exit.
