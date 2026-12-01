## Tunable parameters for Grandma's awareness state machine.
## Defaults are overridden from data/tuning.json ("awareness" section) and
## partially by the per-round DifficultyProfile.
class_name AwarenessConfig
extends RefCounted

## Awareness is a 0..max_awareness meter.
var max_awareness: float = 100.0
## Reaching this while asleep -> SUSPICIOUS (she stirs and sits up).
var suspicious_threshold: float = 22.0
## Reaching this -> INVESTIGATING (she gets up and walks to the sound).
var investigate_threshold: float = 48.0
## Reaching this while she can see the player -> CHASING.
var chase_threshold: float = 90.0
## Awareness lost per second in each state.
var sleeping_decay: float = 4.0
var suspicious_decay: float = 3.0
var searching_decay: float = 2.0
var returning_decay: float = 4.0
## Sound reaches a sleeping Grandma at this fraction.
var sleeping_hearing_factor: float = 0.7
## Minimum per-event gain that updates the investigation point.
var localize_min_gain: float = 0.5
## Seconds she sits up suspicious before dozing off again (if awareness falls).
var suspicious_hold_time: float = 3.5
## Seconds spent searching an area before giving up.
var search_duration: float = 10.0
## Safety timeout for walking to a sound.
var investigate_timeout: float = 25.0
## Seconds without seeing the player before a chase turns into a search.
var lose_sight_time: float = 2.5
## Awareness gained per second while she can see the player (scaled by sight strength).
var sight_gain_per_sec: float = 70.0
## Awareness she keeps after settling back into bed.
var settle_awareness: float = 8.0
## Microphone "rage": extra chase speed while the player is loud.
var mic_chase_boost: float = 0.35
var mic_rage_decay: float = 0.5


func apply(d: Dictionary) -> AwarenessConfig:
	for key in d.keys():
		if key in self:
			set(key, float(d[key]))
	return self
