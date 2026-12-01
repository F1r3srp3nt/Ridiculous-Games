# Shared modules

Small, engine-idiomatic GDScript modules reused across Ridiculous Interactive games.
**This folder is the source of truth.** Games vendor copies with
`Shared/tools/sync_shared.sh Games/<Game>` (modules listed in `Game/shared/MODULES`);
CI runs `--check` to catch drift. Keep modules small and dependency-free; extract
something here only once a second game genuinely needs it.

| Module | Files | What it does |
|---|---|---|
| `Audio` | `mic_noise_processor.gd`, `mic_calibrator.gd`, `microphone_monitor.gd`, `mic_capture_backend.gd`, `godot_mic_capture_backend.gd` | Privacy-preserving microphone loudness: opt-in lifecycle, background stop, permission-denied fallback, adaptive floor, bleed compensation, smoothing, threshold, guided calibration, debug simulation. See `Games/Grandma-Heard-That/Documentation/MICROPHONE_PRIVACY.md`. |
| `GameCore` | `json_save_store.gd` | Atomic local JSON save with `.bak` fallback. |
| `StreamerKit` | `streamer_hud_options.gd`, `streamer_moments.gd` | Streamer HUD preferences (incl. 9:16 Shorts-safe rect) and a local, network-free "clip-worthy moments" signal hub for future optional integrations. |

Class names are global (`class_name`), so a game must not define classes with the same
names.
