# Architecture & Decisions — Grandma Heard That! 0.1

## Runtime overview

```
                ┌──────────────── autoloads ────────────────┐
                │ Audio   buses (Music/SFX/Voice/MicCapture), │
                │         pooled 3D one-shots, loops, music   │
                │ App     data, SaveData+JsonSaveStore,       │
                │         settings, InputMap, MicrophoneMonitor│
                │         StreamerHudOptions, StreamerMoments  │
                └──────────────────────────────────────────────┘
main.tscn ─ Main (router): Splash → MainMenu → [MicConsent] → Game
                              ↘ Settings / Calibration overlays

Game (Node3D, also the "ctx" world context)
 ├─ WorldEnvironment (fog, glow, moonlit ambient)
 ├─ House            ← HouseBuilder (batched meshes, colliders, lights, props, zones, waypoints)
 ├─ Player           ← input actions + TouchControls vectors
 ├─ Grandma          ← AwarenessModel + Hearing + WaypointGraph + GrandmaRig
 ├─ Hud / TouchControls / GameOverlays (CanvasLayers)
 └─ ObjectiveMarker

noise:  props/player/mic ──ctx.emit_noise()──▶ Grandma.hear_noise ─(occlusion ray, Hearing)─▶ AwarenessModel.hear
events: props/zones ──ctx.report_event()──▶ ObjectiveTracker ──▶ GameSession ──▶ SaveData (JsonSaveStore)
```

## Layering

| Layer | Folder | Depends on | Tested by |
|---|---|---|---|
| Pure logic (`RefCounted`) | `scripts/core`, `shared/*` (except the Godot mic backend) | nothing scene-related | unit tests |
| Nodes / presentation | `scripts/world`, `scripts/actors`, `scripts/ui`, `scripts/game` | pure logic, autoloads | integration tests + rendered screenshots |
| Data | `data/*.json` | — | unit tests load the real files |

Every gameplay rule worth testing lives in the pure layer: `AwarenessModel`,
`AwarenessConfig`, `Hearing`, `DifficultyModel`, `RoundCatalog`, `ObjectiveTracker`,
`GameSession`, `SaveData`, `MicNoiseProcessor`, `MicCalibrator`, `StreamerHudOptions`.

## Decisions (ADR-style)

### ADR-1 Godot 4.3-stable, GDScript, Mobile renderer
Pinned to one version so the editor, CI and the iOS export template always match
(templates are version-locked). Mobile renderer for iOS (Metal via MoltenVK); the
compatibility renderer is used only for headless screenshots here.
*Revisit:* move to the next stable 4.x once tested on devices.

### ADR-2 Monorepo with independent game folders
Each game has its own Godot project, `VERSION`, export presets, workflows (path-filtered)
and tag namespace. No root-level build that couples games.

### ADR-3 Shared modules are vendored per game
Godot only loads files under `res://`. Symlinks are brittle across OSes and exports.
`Shared/` is the source of truth; `Shared/tools/sync_shared.sh` copies modules listed in
`Game/shared/MODULES` into `Game/shared/<module>/`. CI fails if a copy drifts. A game that
needs to pin an older module can remove it from `MODULES` and own its copy.
Shared modules today: `Audio` (mic pipeline), `GameCore` (`JsonSaveStore`), `StreamerKit`.
Deliberately *not* shared yet: anything Grandma-specific (state machine, rounds, house).

### ADR-4 Pure logic separated from nodes
Lets the awareness rules, mic DSP, difficulty curves, objectives, saving and restart be
tested in milliseconds without a scene, and keeps the node scripts thin.

### ADR-5 Procedural, original content
- **Geometry** is boxes generated from code, batched into one vertex-coloured mesh per room
  (`MeshBatcher`): ~10 draw calls for the whole house, no texture memory, battery friendly.
- **Audio** is synthesized offline by `Assets/Audio/tools/synth_audio.py` (numpy, fixed
  seeds, reproducible) — no samples, no third-party material.
- **Grandma** is a primitive-built rig with procedural animation and an original look
  (curlers, glasses, shawl, fluffy slippers; she brandishes a *slipper*, never a weapon).
- **Voice lines** are original, shown as subtitles over synthesized gibberish.

### ADR-6 Waypoint graph + AStar3D instead of runtime navmesh baking
The house is hand-designed data, so its walkable graph is too. Deterministic, trivial CPU
cost on phones, easy to validate (a test asserts every room is reachable). Grandma follows
waypoints with a `CharacterBody3D`, skips ahead when she has line of sight, has stuck
recovery, and goes straight at the player when she can see them. Stairs are a ramp
collider under visual steps.
*Revisit:* a baked `NavigationRegion3D` if layouts become procedural.

### ADR-7 Awareness is a meter plus a state machine
`awareness` (0–100) rises with perceived sound and sight and decays per state;
thresholds drive `SLEEPING → SUSPICIOUS → INVESTIGATING → SEARCHING → RETURNING_TO_SLEEP`,
and sustained sight drives `CHASING`. Arrival/bed events come from the controller. All
thresholds and decay rates live in `data/tuning.json`; per-round values come from
`DifficultyModel`. Continuous sounds only re-target her when the source moves by >1 m
(prevents re-planning every frame — a bug found by integration tests).

### ADR-8 Hearing model
`perceived = loudness / (1 + d / 6 m) × occlusion` (walls/doors by raycast; the player's
real voice is occluded less than footsteps; another floor halves it), then
× Grandma's hearing multiplier × 0.7 while asleep. Inverse-distance (not inverse-square)
so a microwave beep in the kitchen genuinely carries to the bedroom. Balance *intent* is
encoded as tests (`test_balance_intent.gd`): e.g. sneaking a cookie never wakes her, the
microwave beep always does, walking the creaky floor does, sneaking it doesn't.

### ADR-9 Microphone: explicit opt-in, amplitude only, graceful fallback
See [MICROPHONE_PRIVACY.md](MICROPHONE_PRIVACY.md). The in-game consent screen appears
before the OS prompt. Capture goes through a *muted* bus with `AudioEffectCapture`; each
frame's buffer is reduced to one RMS number and discarded. Denied permission / no device
is detected as "no signal within 3 s" → `UNAVAILABLE`, and the game continues with
in-game noise only. A pluggable `MicCaptureBackend` makes all of this testable.

### ADR-10 Data-driven rounds
A round is JSON: intro text, prop configuration, door states, sleep gags, an ordered list
of `{event, target}` steps and optional `rewind_on` rules. World objects only *report*
events (`pickup cookie`, `enter_zone blanket_fort`, `microwave_stopped_hot microwave` …).
New rounds that reuse existing props/events need no code. New props add new event names.

### ADR-11 In-place instant restart
The house is built once per session; restart resets props, doors, player, Grandma and the
tracker (`reset_for_round`). No scene reload, so "TRY AGAIN" is instant.

### ADR-12 UI built in code with one theme (`UiKit`)
No `.tres`/`.tscn` UI files to drift; all screens share palette, typography (system font,
heavy weight) and widgets. Lesson learned from rendered screenshots: top-level Controls
must use `set_anchors_and_offsets_preset`, and HUD panels must `reset_size()` because
non-container Controls never shrink.

### ADR-13 Touch controls with true multi-touch
`TouchControls` handles `InputEventScreenTouch/Drag` per finger (joystick, look, buttons)
and emits the same InputMap actions as keyboard and gamepad. Mouse clicks only interact
while the mouse is captured, so emulated touch→mouse events never double-trigger.

### ADR-14 Streamer integrations stay optional and local
`StreamerMoments` is an in-process signal hub with no subscribers by default and no
network code. Future integrations (OBS markers, chat) must be separate, opt-in modules.

## Collision layers

| Bit | Name | Used by |
|---|---|---|
| 1 | world | static house geometry |
| 2 | doors | door panels, fridge door (block player, sight and sound) |
| 3 | player | player body |
| 4 | grandma | Grandma body (she ignores doors: she barges them open) |
| 5 | interact | `Interactable` areas |
| 6 | zones | reserved (zones are AABB checks) |

## Performance notes
Mobile renderer, MSAA 2×, no real-time shadows, ≤ 9 always-on omni lights, glow only for
emissive bits, 60 FPS cap with a 30 FPS battery-saver option, batched geometry, pooled
audio players. Not yet profiled on a device (see limitations).
