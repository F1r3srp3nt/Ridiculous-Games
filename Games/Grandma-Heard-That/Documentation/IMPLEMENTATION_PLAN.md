# Grandma Heard That! — Implementation Plan (Milestone 0.1 "Vertical Slice")

Studio: **Ridiculous Interactive** · A Hakmi Capital Group production

## 1. Starting point

The repository contained only a one-line `README.md` on `main`. Nothing had to be moved or
overwritten. Development happens on a dedicated branch and is proposed through a pull request;
nothing is merged to `main` without explicit authorization.

## 2. Goals of this milestone

A playable, testable vertical slice that already *feels* like the game:

| Goal | Approach |
|---|---|
| Enter and navigate the house | Procedurally built low-poly house (8 spaces incl. staircase + basement), first-person controller with touch, keyboard/mouse and gamepad input |
| Grandma sleeps, investigates, chases | Pure-logic awareness state machine (`AwarenessModel`) driven by a node controller with waypoint pathfinding, hearing and line of sight |
| Mic or simulated noise affects play | Shared `MicrophoneMonitor` + `MicNoiseProcessor` (amplitude only, never recorded) feeding the same noise bus as in-game sounds |
| First five objectives playable | Data-driven `rounds.json` + generic event-matching `ObjectiveTracker` |
| Hide, fail, restart, progress | Hiding spots, comedic caught sequence, instant in-place restart, local save |
| Icon in iOS configuration | Supplied artwork resized (no edits) to every iOS slot, referenced from `export_presets.cfg` |
| Local progress saved | Atomic JSON save in `user://` (shared `JsonSaveStore`) |
| Tests and build validation run | Headless Godot test runner (unit + integration), CI workflow with path filters, iOS export workflow |
| Limitations documented | `KNOWN_LIMITATIONS.md` |

## 3. Key decisions (details in `ARCHITECTURE.md`)

1. **Godot 4.3 stable + GDScript**, Mobile renderer. 4.3 is pinned so local, CI and iOS template
   versions always match.
2. **Pure logic separated from nodes.** Awareness, hearing, difficulty, objectives, rounds, session,
   save data and mic signal processing are `RefCounted` classes with no scene dependencies, so they
   are unit-testable headless and reusable.
3. **Shared code is vendored, not referenced.** Godot cannot load files outside a project, so
   `Shared/*` is the source of truth and `Shared/tools/sync_shared.sh <game>` copies it into
   `Game/shared/`. Each game therefore pins its own copy (independent release lifecycle). CI checks
   the copy is in sync.
4. **Procedural content.** House geometry is generated from a data layout and batched into one
   vertex-coloured mesh per room (few draw calls, battery friendly). Audio is original procedural
   synthesis generated offline by a committed Python script. No third-party assets.
5. **Waypoint-graph pathfinding (AStar3D)** instead of runtime navmesh baking: deterministic,
   cheap on mobile, trivially testable, and the house layout is already data.
6. **Explicit mic opt-in.** The game asks in its own UI before the OS prompt ever appears. Denial,
   missing hardware or backgrounding fall back to a fully playable mode.
7. **Data-driven rounds.** New rounds are JSON entries composed from existing event types
   (`pickup`, `enter_zone`, `open`, `close`, `microwave_*` …) — no core code changes needed.

## 4. Work breakdown

1. Monorepo skeleton, `.gitignore`, versioning, shared-module sync tooling.
2. Shared modules: `Audio` (mic processor, calibrator, monitor), `GameCore` (JSON save store),
   `StreamerKit` (HUD options + "moments" signal hub, no network).
3. Core logic: awareness, hearing, difficulty, round catalog, objective tracker, session, save data.
4. World: house builder + layout data, doors, hiding spots, creaky floors, zones, props
   (cookie jar, fridge, microwave, phone, pickups), lighting and atmosphere.
5. Actors: first-person player, Grandma controller + procedural low-poly rig and animation.
6. UI: splash (studio + production credit), main menu, settings, mic consent and calibration,
   streamer mode, HUD (round, objective, noise meter, mic indicator, awareness), pause, round intro,
   round cleared, game over with "blame", touch controls.
7. Audio direction: buses (Music / SFX / Voice / muted MicCapture), procedural SFX/voice/music.
8. iOS: icon generation, export preset, privacy strings, launch screen, build workflow.
9. Tests: headless runner, unit tests, integration smoke tests.
10. Documentation: architecture, rounds 1–100 design (clearly marked as planned), mic privacy,
    build instructions, test results, known limitations.

## 5. Explicitly out of scope for this milestone

Android distribution, monetization of any kind, accounts, online services, streaming-platform
integrations, App Store submission, rounds 6–100 content (designed and documented only).
