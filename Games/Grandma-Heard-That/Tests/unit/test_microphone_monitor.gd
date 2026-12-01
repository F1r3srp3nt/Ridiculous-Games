## Lifecycle of the microphone: consent, permission-denied fallback,
## backgrounding and debug simulation — using a fake capture backend.
extends "../framework/test_case.gd"

const Status := MicrophoneMonitor.Status


class FakeBackend:
	extends MicCaptureBackend
	var can_start := true
	var rms := 0.0
	var frames := 512
	var started := 0
	var stopped := 0
	var running := false

	func start(_host: Node) -> bool:
		started += 1
		running = can_start
		return can_start

	func stop() -> void:
		stopped += 1
		running = false

	func read() -> Dictionary:
		if not running:
			return {"frames": 0, "rms": 0.0}
		return {"frames": frames, "rms": rms}


var backend: FakeBackend
var mic: MicrophoneMonitor


func before_each() -> void:
	backend = FakeBackend.new()
	mic = MicrophoneMonitor.new(backend)


func after_each() -> void:
	mic.free()


func _tick(seconds: float) -> void:
	for i in int(seconds * 60):
		mic.tick(1.0 / 60.0)


func test_capture_never_starts_without_consent() -> void:
	_tick(1.0)
	assert_eq(mic.status, Status.OFF)
	assert_eq(backend.started, 0)
	assert_true(mic.is_fallback())
	assert_almost(mic.get_level(), 0.0)


func test_consent_starts_capture_and_signal_activates() -> void:
	backend.rms = 0.001
	mic.set_enabled(true)
	assert_eq(mic.status, Status.STARTING)
	_tick(0.1)
	assert_eq(mic.status, Status.ACTIVE)
	assert_false(mic.is_fallback())


func test_permission_denied_silence_falls_back_after_timeout() -> void:
	backend.rms = 0.0  # denied permission => pure digital silence
	mic.set_enabled(true)
	_tick(mic.start_timeout + 0.2)
	assert_eq(mic.status, Status.UNAVAILABLE)
	assert_true(backend.stopped >= 1, "capture stopped after denial")
	assert_true(mic.is_fallback())
	assert_almost(mic.get_level(), 0.0)
	assert_almost(mic.get_excess(), 0.0)


func test_backend_refusing_to_start_is_unavailable_immediately() -> void:
	backend.can_start = false
	mic.set_enabled(true)
	assert_eq(mic.status, Status.UNAVAILABLE)
	assert_true(mic.is_fallback())


func test_device_dropout_while_active_falls_back() -> void:
	backend.rms = 0.01
	mic.set_enabled(true)
	_tick(0.5)
	backend.frames = 0
	_tick(mic.dropout_timeout + 0.2)
	assert_eq(mic.status, Status.UNAVAILABLE)


func test_backgrounding_stops_capture_and_resume_restarts() -> void:
	backend.rms = 0.01
	mic.set_enabled(true)
	_tick(0.2)
	mic.on_backgrounded()
	assert_eq(mic.status, Status.PAUSED)
	assert_false(backend.running, "no capture in background")
	mic.on_foregrounded()
	assert_eq(mic.status, Status.STARTING)
	assert_true(backend.running)


func test_disable_stops_capture() -> void:
	backend.rms = 0.01
	mic.set_enabled(true)
	_tick(0.2)
	mic.set_enabled(false)
	assert_eq(mic.status, Status.OFF)
	assert_false(backend.running)


func test_loud_input_produces_excess() -> void:
	backend.rms = 0.6
	mic.processor.noise_floor_db = -60.0
	mic.set_enabled(true)
	_tick(0.5)
	assert_true(mic.is_loud())
	assert_gt(mic.get_excess(), 0.0)


func test_simulation_works_even_when_unavailable() -> void:
	backend.can_start = false
	mic.set_enabled(true)
	mic.simulation_enabled = true
	mic.simulated_level = 0.9
	assert_false(mic.is_fallback())
	assert_true(mic.is_loud())
	assert_eq(mic.status_label(), "SIMULATED")


func test_retry_after_denial() -> void:
	backend.rms = 0.0
	mic.set_enabled(true)
	_tick(mic.start_timeout + 0.2)
	assert_eq(mic.status, Status.UNAVAILABLE)
	backend.rms = 0.01  # user granted permission in system settings
	mic.retry()
	_tick(0.1)
	assert_eq(mic.status, Status.ACTIVE)
