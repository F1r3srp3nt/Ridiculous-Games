## Grandma's awareness state machine (pure logic, no scene access).
##
##   SLEEPING ──noise──▶ SUSPICIOUS ──more noise──▶ INVESTIGATING ──arrived──▶ SEARCHING
##      ▲                    │ (dozes off)              │  ▲                       │ timeout
##      │                    ▼                          │  └──── loud noise ───────┤
##      └──── in bed ◀── RETURNING_TO_SLEEP ◀───────────┴───────────────────────────┘
##
##   Any awake state ──sees player long enough──▶ CHASING ──loses sight──▶ SEARCHING
##
## The node controller (grandma.gd) feeds it perceived noises, sight results,
## arrival notifications and time; it reads `state`, `point_of_interest` and
## `chase_speed_multiplier()` back.
class_name AwarenessModel
extends RefCounted

enum State { SLEEPING, SUSPICIOUS, INVESTIGATING, SEARCHING, CHASING, RETURNING_TO_SLEEP }

const STATE_NAMES := ["Sleeping", "Suspicious", "Investigating", "Searching", "Chasing", "Returning to sleep"]

signal state_changed(old_state: int, new_state: int)
## Emitted when a new sound location should be investigated.
signal point_of_interest_changed(position: Vector3)

var config: AwarenessConfig
var hearing_multiplier: float = 1.0

var state: int = State.SLEEPING
var awareness: float = 0.0
var state_time: float = 0.0
var point_of_interest: Vector3 = Vector3.ZERO
var has_point_of_interest: bool = false
var player_visible: bool = false
var time_since_seen: float = INF
var last_seen_position: Vector3 = Vector3.ZERO
## 0..1 microphone-driven rage (decays over time).
var mic_rage: float = 0.0
## Label of the noise that most recently raised her state (for the "blame" screen).
var last_alert_source: String = ""


func _init(p_config: AwarenessConfig = null) -> void:
	config = p_config if p_config != null else AwarenessConfig.new()


func reset() -> void:
	awareness = 0.0
	state_time = 0.0
	has_point_of_interest = false
	player_visible = false
	time_since_seen = INF
	mic_rage = 0.0
	last_alert_source = ""
	_set_state(State.SLEEPING)


static func state_name(s: int) -> String:
	return STATE_NAMES[s] if s >= 0 and s < STATE_NAMES.size() else "?"


func is_awake() -> bool:
	return state != State.SLEEPING


func is_mobile() -> bool:
	return state in [State.INVESTIGATING, State.SEARCHING, State.CHASING, State.RETURNING_TO_SLEEP]


## Feed a sound. `perceived` is the loudness at Grandma's ears after distance and
## occlusion (see Hearing). Returns the awareness actually gained.
func hear(perceived: float, position: Vector3, source: String = "") -> float:
	if perceived <= 0.0:
		return 0.0
	var gain := perceived * hearing_multiplier
	if state == State.SLEEPING:
		gain *= config.sleeping_hearing_factor
	awareness = minf(config.max_awareness, awareness + gain)
	if gain >= config.localize_min_gain and state != State.CHASING:
		# Only a sound from a meaningfully different place redirects her, so a
		# continuous sound (a giggle, a hum) doesn't make her re-plan every frame.
		var moved := not has_point_of_interest or position.distance_to(point_of_interest) > 1.0
		point_of_interest = position
		has_point_of_interest = true
		if state == State.INVESTIGATING and moved:
			point_of_interest_changed.emit(position)

	var next := state
	match state:
		State.SLEEPING:
			if awareness >= config.investigate_threshold:
				next = State.INVESTIGATING
			elif awareness >= config.suspicious_threshold:
				next = State.SUSPICIOUS
		State.SUSPICIOUS:
			if awareness >= config.investigate_threshold:
				next = State.INVESTIGATING
			else:
				state_time = 0.0  # still hearing things: stay alert longer
		State.SEARCHING, State.RETURNING_TO_SLEEP:
			if awareness >= config.investigate_threshold and gain >= config.localize_min_gain:
				next = State.INVESTIGATING
	if next != state:
		# Record the culprit before listeners hear about the change.
		if source != "":
			last_alert_source = source
		_set_state(next)
	return gain


## Feed the result of a line-of-sight check this frame.
## `strength` scales how fast she recognises the player (close/lit = higher).
func observe_player(visible: bool, position: Vector3, delta: float, strength: float = 1.0) -> void:
	player_visible = visible and state != State.SLEEPING
	if player_visible:
		time_since_seen = 0.0
		last_seen_position = position
		point_of_interest = position
		has_point_of_interest = true
		if state != State.CHASING:
			awareness = minf(config.max_awareness, awareness + config.sight_gain_per_sec * strength * delta)
			if awareness >= config.chase_threshold:
				last_alert_source = "Grandma saw you"
				_set_state(State.CHASING)
	else:
		time_since_seen += delta


## Register microphone loudness above threshold (0..1).
func register_mic(excess: float, delta: float) -> void:
	mic_rage = maxf(mic_rage - config.mic_rage_decay * delta, clampf(excess, 0.0, 1.0))


## Movement speed multiplier while chasing: louder players make her faster.
func chase_speed_multiplier() -> float:
	if state != State.CHASING:
		return 1.0
	return 1.0 + clampf(mic_rage, 0.0, 1.0) * config.mic_chase_boost


func tick(delta: float) -> void:
	state_time += delta
	mic_rage = maxf(mic_rage - config.mic_rage_decay * delta, 0.0)
	match state:
		State.SLEEPING:
			_decay(config.sleeping_decay, delta)
		State.SUSPICIOUS:
			_decay(config.suspicious_decay, delta)
			if state_time >= config.suspicious_hold_time and awareness < config.suspicious_threshold:
				_set_state(State.SLEEPING)
		State.INVESTIGATING:
			if state_time >= config.investigate_timeout:
				_set_state(State.SEARCHING)
		State.SEARCHING:
			_decay(config.searching_decay, delta)
			if state_time >= config.search_duration:
				_set_state(State.RETURNING_TO_SLEEP)
		State.CHASING:
			awareness = config.max_awareness
			if time_since_seen >= config.lose_sight_time:
				point_of_interest = last_seen_position
				has_point_of_interest = true
				awareness = config.investigate_threshold
				_set_state(State.SEARCHING)
		State.RETURNING_TO_SLEEP:
			_decay(config.returning_decay, delta)


func notify_reached_point_of_interest() -> void:
	if state == State.INVESTIGATING:
		_set_state(State.SEARCHING)


func notify_reached_bed() -> void:
	if state == State.RETURNING_TO_SLEEP:
		awareness = minf(awareness, config.settle_awareness)
		_set_state(State.SLEEPING)


## Forces a chase (e.g. she opens the wardrobe you giggled in).
func force_chase(position: Vector3, source: String) -> void:
	last_seen_position = position
	time_since_seen = 0.0
	awareness = config.max_awareness
	last_alert_source = source
	_set_state(State.CHASING)


func _decay(rate: float, delta: float) -> void:
	awareness = maxf(0.0, awareness - rate * delta)


func _set_state(s: int) -> void:
	if s == state:
		state_time = 0.0
		return
	var old := state
	state = s
	state_time = 0.0
	state_changed.emit(old, s)
