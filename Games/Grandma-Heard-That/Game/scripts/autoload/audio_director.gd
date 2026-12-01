## Audio routing (autoload "Audio"): Music / SFX / Voice buses, pooled 3D
## one-shots, owned loops, and crossfading music. All audio is original
## procedural synthesis (assets/audio/manifest.json). Missing files are skipped
## silently so the game never breaks because of audio.
extends Node

const ROOT := "res://assets/audio/"
const POOL_SIZE := 18

var _cache: Dictionary = {}
var _pool: Array[AudioStreamPlayer3D] = []
var _pool_next: int = 0
var _ui_player: AudioStreamPlayer
var _loops: Dictionary = {}  # owner instance id -> AudioStreamPlayer3D
var _music_a: AudioStreamPlayer
var _music_b: AudioStreamPlayer
var _music_name: String = ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for bus in ["Music", "SFX", "Voice"]:
		if AudioServer.get_bus_index(bus) == -1:
			AudioServer.add_bus()
			var idx := AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus)
			AudioServer.set_bus_send(idx, "Master")
	for i in POOL_SIZE:
		var p := AudioStreamPlayer3D.new()
		p.bus = "SFX"
		p.unit_size = 4.0
		p.max_distance = 30.0
		p.attenuation_filter_cutoff_hz = 6000.0
		add_child(p)
		_pool.append(p)
	_ui_player = AudioStreamPlayer.new()
	_ui_player.bus = "SFX"
	add_child(_ui_player)
	_music_a = AudioStreamPlayer.new()
	_music_b = AudioStreamPlayer.new()
	for m in [_music_a, _music_b]:
		m.bus = "Music"
		m.volume_db = -80.0
		add_child(m)


func set_bus_volume(bus: String, linear: float) -> void:
	var idx := AudioServer.get_bus_index(bus)
	if idx == -1:
		return
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(linear, 0.0001)))
	AudioServer.set_bus_mute(idx, linear <= 0.001)


func get_stream(sound: String) -> AudioStream:
	if _cache.has(sound):
		return _cache[sound]
	var stream: AudioStream = null
	for folder in ["sfx/", "voice/", "music/"]:
		for ext in [".wav", ".ogg"]:
			var path: String = ROOT + folder + sound + ext
			if ResourceLoader.exists(path):
				stream = load(path)
				break
		if stream:
			break
	_cache[sound] = stream
	return stream


func _bus_for(sound: String) -> String:
	return "Voice" if sound.begins_with("grandma_") else "SFX"


func play_ui(sound: String, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	var s := get_stream(sound)
	if s == null:
		return
	_ui_player.stream = s
	_ui_player.volume_db = volume_db
	_ui_player.pitch_scale = pitch
	_ui_player.play()


func play_at(sound: String, pos: Vector3, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	var s := get_stream(sound)
	if s == null:
		return
	var p := _pool[_pool_next]
	_pool_next = (_pool_next + 1) % _pool.size()
	p.stop()
	p.stream = s
	p.bus = _bus_for(sound)
	p.global_position = pos
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.play()


## A looping sound owned by `owner` (one loop per owner).
func start_loop(owner: Object, sound: String, pos: Vector3, volume_db: float = 0.0) -> void:
	stop_loop(owner)
	var s := _looped(get_stream(sound))
	if s == null:
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = s
	p.bus = _bus_for(sound)
	p.unit_size = 4.0
	p.max_distance = 30.0
	p.volume_db = volume_db
	add_child(p)
	p.global_position = pos
	p.play()
	_loops[owner.get_instance_id()] = p


func stop_loop(owner: Object) -> void:
	var id := owner.get_instance_id()
	if _loops.has(id):
		var p: AudioStreamPlayer3D = _loops[id]
		_loops.erase(id)
		if is_instance_valid(p):
			p.queue_free()


func stop_all_loops() -> void:
	for id in _loops.keys():
		var p: AudioStreamPlayer3D = _loops[id]
		if is_instance_valid(p):
			p.queue_free()
	_loops.clear()


func play_music(track: String, fade: float = 1.2) -> void:
	if track == _music_name:
		return
	_music_name = track
	var incoming := _music_b if _music_a.playing and _music_a.volume_db > -40.0 else _music_a
	var outgoing := _music_a if incoming == _music_b else _music_b
	var tw := create_tween().set_parallel(true)
	tw.tween_property(outgoing, "volume_db", -80.0, fade)
	var s := _looped(get_stream(track)) if track != "" else null
	if s != null:
		incoming.stream = s
		incoming.volume_db = -40.0
		incoming.play()
		tw.tween_property(incoming, "volume_db", 0.0, fade)


func stop_music(fade: float = 0.8) -> void:
	play_music("", fade)


func _looped(s: AudioStream) -> AudioStream:
	if s == null:
		return null
	if s is AudioStreamWAV:
		var w: AudioStreamWAV = s.duplicate()
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		var bytes_per_sample := (2 if w.format == AudioStreamWAV.FORMAT_16_BITS else 1) * (2 if w.stereo else 1)
		w.loop_end = w.data.size() / bytes_per_sample
		return w
	if s is AudioStreamOggVorbis:
		var o: AudioStreamOggVorbis = s.duplicate()
		o.loop = true
		return o
	return s
