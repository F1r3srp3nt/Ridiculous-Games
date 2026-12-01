## Abstract source of microphone amplitude. The default implementation
## (`GodotMicCaptureBackend`) uses Godot's audio input; tests inject fakes.
##
## A backend only ever reports *amplitudes*. It must never keep, write or send
## audio samples.
##
## Part of Ridiculous Interactive Shared/Audio.
class_name MicCaptureBackend
extends RefCounted


## Begin capturing. Returns false if capture can't even be attempted
## (e.g. audio input disabled in the project or no permission API).
func start(_host: Node) -> bool:
	return false


func stop() -> void:
	pass


## Read everything captured since the last call and discard it.
## Returns { "frames": int, "rms": float } where rms is linear 0..1.
func read() -> Dictionary:
	return {"frames": 0, "rms": 0.0}


## Linear peak amplitude of the game's own audio output (for bleed compensation).
func game_output_level() -> float:
	return 0.0
