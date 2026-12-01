# Changelog — Grandma Heard That!

## 0.1.0 — Vertical slice (unreleased)
- Procedural low-poly house: living room (blanket fort), kitchen, hallway with creaky
  boards, Grandma's bedroom, bathroom, staircase, basement; doors; six hiding spots.
- Grandma: awareness state machine (sleeping, suspicious, investigating, searching,
  chasing, returning to sleep), hearing with occlusion, line of sight, waypoint
  pathfinding, door barging, hiding-spot checks, difficulty scaling, sleep gags, original
  voice lines, procedural low-poly rig and animation, comedic non-violent catch.
- Five data-driven rounds; remix/endless placeholders beyond round 5.
- Microphone: explicit opt-in, loudness-only capture, calibration, threshold, smoothing,
  adaptive floor, game-audio bleed compensation, background stop, denied-permission
  fallback, debug simulation; louder player ⇒ faster chasing Grandma.
- UI: studio splash + production credit, main menu with key art, settings, mic consent &
  calibration, streamer mode, HUD (round, timer, objective, noise & mic meters, awareness
  eye), touch controls, pause, round intro/clear, game over with blame, instant restart,
  personal best.
- Original procedural SFX, voice and music.
- Local save (atomic JSON + backup), settings persistence.
- iOS icon set from supplied artwork, export preset, Xcode export script.
- 97 automated tests; path-filtered CI.
