## Microphone capture through Godot's audio input.
##
## Signal path: AudioStreamMicrophone -> muted "MicCapture" bus -> AudioEffectCapture.
## The bus is muted so the player's voice is never played back. Effects on a muted
## bus still run, which lets us read the frames, compute an RMS value and throw the
## frames away immediately. Nothing is buffered beyond the capture effect's own
## 0.1 s ring buffer, and nothing is written anywhere.
##
## Requires `audio/driver/enable_input=true` in project settings. On iOS the audio
## session category must allow recording ("Play and Record") and the export preset
## must include a microphone usage description; the OS permission prompt appears
## the first time capture starts.
##
## Part of Ridiculous Interactive Shared/Audio.
class_name GodotMicCaptureBackend
extends MicCaptureBackend

const BUS_NAME := "MicCapture"
const ANDROID_PERMISSION := "android.permission.RECORD_AUDIO"

var _player: AudioStreamPlayer
var _capture: AudioEffectCapture
var _bus_index := -1


func start(host: Node) -> bool:
	if not ProjectSettings.get_setting("audio/driver/enable_input", false):
		push_warning("MicCapture: audio/driver/enable_input is disabled.")
		return false
	if OS.get_name() == "Android":
		# Returns true if already granted; otherwise the OS dialog is shown and the
		# monitor's start timeout handles a refusal.
		OS.request_permission(ANDROID_PERMISSION)
	_ensure_bus()
	if _player == null or not is_instance_valid(_player):
		_player = AudioStreamPlayer.new()
		_player.name = "MicCapturePlayer"
		_player.stream = AudioStreamMicrophone.new()
		_player.bus = BUS_NAME
		host.add_child(_player)
	_capture.clear_buffer()
	_player.play()
	return true


func stop() -> void:
	if _player != null and is_instance_valid(_player):
		_player.stop()
	if _capture != null:
		_capture.clear_buffer()


func read() -> Dictionary:
	if _capture == null:
		return {"frames": 0, "rms": 0.0}
	var available := _capture.get_frames_available()
	if available <= 0:
		return {"frames": 0, "rms": 0.0}
	var frames := _capture.get_buffer(available)
	var rms := MicNoiseProcessor.rms_of_frames(frames)
	frames.clear()
	return {"frames": available, "rms": rms}


func game_output_level() -> float:
	var left := AudioServer.get_bus_peak_volume_left_db(0, 0)
	var right := AudioServer.get_bus_peak_volume_right_db(0, 0)
	return db_to_linear(maxf(left, right))


func _ensure_bus() -> void:
	_bus_index = AudioServer.get_bus_index(BUS_NAME)
	if _bus_index == -1:
		AudioServer.add_bus()
		_bus_index = AudioServer.bus_count - 1
		AudioServer.set_bus_name(_bus_index, BUS_NAME)
	AudioServer.set_bus_mute(_bus_index, true)
	AudioServer.set_bus_send(_bus_index, "Master")
	_capture = null
	for i in AudioServer.get_bus_effect_count(_bus_index):
		var e := AudioServer.get_bus_effect(_bus_index, i)
		if e is AudioEffectCapture:
			_capture = e
	if _capture == null:
		_capture = AudioEffectCapture.new()
		_capture.buffer_length = 0.1
		AudioServer.add_bus_effect(_bus_index, _capture)
