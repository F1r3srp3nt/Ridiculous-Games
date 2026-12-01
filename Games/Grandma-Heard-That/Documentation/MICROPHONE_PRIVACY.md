# Microphone & Privacy

Grandma reacts to **how loud the player is in real life**. This document is the contract
for how the microphone is used. It applies to the shared module `Shared/Audio` and to the
game.

## What happens

1. **Explicit opt-in first.** The first time the player presses Play, an in-game screen
   explains what the microphone is for and offers *Use my microphone* or *Play without
   mic*. Only after *Use my microphone* does the game start capture — which is what makes
   iOS show its own permission prompt. The choice can be changed in Settings at any time.
2. **Loudness only.** Audio flows `AudioStreamMicrophone → "MicCapture" bus (muted) →
   AudioEffectCapture`. Every frame the captured frames are reduced to a single RMS value
   and **discarded**. The capture ring buffer is 0.1 s. Nothing is played back (the bus is
   muted), recorded, written to disk, or transmitted. There is no network code.
3. **Stored values.** Only calibration numbers are saved locally (noise floor dB,
   sensitivity, threshold, bleed coefficient) and the on/off choice.
4. **Background = off.** On `NOTIFICATION_APPLICATION_PAUSED` / focus loss the capture is
   stopped (status `PAUSED`) and restarted on return if the player had opted in. The game
   also auto-pauses.
5. **Fully playable without it.** If permission is denied, no device exists, or the
   signal is pure digital silence for 3 s (what a denied iOS/Android stream looks like),
   the status becomes `UNAVAILABLE`, the level reads 0, the HUD says *"MIC: UNAVAILABLE
   (playing without mic)"*, and only in-game noise matters. *Retry* in Settings re-tests.

## Signal processing (`MicNoiseProcessor`)

| Stage | Purpose |
|---|---|
| Game-audio bleed compensation | subtract `bleed_coefficient × game output level` (master bus peak) so Grandma's own yells and the microwave beep don't trigger the mic |
| Adaptive noise floor (minimum statistics, 8 s window) | learns steady background (fans, traffic) but never learns screams, which always have quieter gaps around them |
| Normalisation | dB above floor + margin → 0–1, × sensitivity |
| Smoothing | fast attack (≈ 45 ms), slow release (≈ 330 ms) |
| Threshold | only the part above the threshold becomes in-game noise (`excess`) |

**Calibration** (`MicCalibrator`, Settings → Calibrate): 3 s silence (floor), 2 s test
sound while silent (bleed), 3 s normal voice (sensitivity so a normal voice lands at 0.7).
Reports `no_signal` / `too_quiet` honestly.

## Gameplay effects

- Above-threshold loudness is emitted as noise at the player's position
  (`mic_per_sec` in `tuning.json`), carried through walls better than footsteps.
- While Grandma is **chasing**, loudness raises a decaying "rage" that adds up to **+35 %**
  speed (`mic_chase_boost`). Screaming makes things worse — that's the joke.
- A giggle from inside a hiding spot while she is within ~5 m compromises the spot.
- The game-over screen says when *your voice* was what woke her.

## Debug & accessibility

Settings → Debug → *Mic simulation controls*: hold **M** (keyboard) or the on-screen
**SCREAM (sim)** button to inject a full-volume "scream" without a microphone. Works in
every mic status, including denied.

## Platform notes

- iOS: `audio/general/ios/session_category = Play and Record`, `NSMicrophoneUsageDescription`
  set in the export preset. **Unverified on device:** output routing under Play-and-Record
  (receiver vs. speaker), and whether a denied permission yields silence or no frames —
  both are handled, but must be confirmed on hardware.
- Android (future): `OS.request_permission("android.permission.RECORD_AUDIO")` is already
  called by the backend; the export preset will need the RECORD_AUDIO permission.
- A native bridge that queries the real permission state (AVAudioSession
  `recordPermission`) would replace the 3-second silence heuristic; the
  `MicCaptureBackend` interface is where it would plug in.

## Reuse in other games

`MicrophoneMonitor`, `MicNoiseProcessor`, `MicCalibrator`, `MicCaptureBackend` and
`GodotMicCaptureBackend` have no Grandma-specific code. Add `Audio` to a game's
`Game/shared/MODULES`, run `Shared/tools/sync_shared.sh`, add a `MicrophoneMonitor` node,
and read `get_level()` / `get_excess()`.
