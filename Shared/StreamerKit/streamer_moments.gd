## Local signal hub for "clip-worthy" moments. Games emit moments; optional
## integrations (OBS markers, chat overlays, replay buffers …) may subscribe in
## the future. Nothing here touches the network, and nothing is subscribed by
## default — integrations must remain optional modules.
##
## Part of Ridiculous Interactive Shared/StreamerKit.
class_name StreamerMoments
extends RefCounted

signal moment(kind: String, data: Dictionary)

## Rolling in-memory list of recent moments (never persisted).
var recent: Array[Dictionary] = []
var max_recent: int = 20


func emit_moment(kind: String, data: Dictionary = {}) -> void:
	var entry := data.duplicate()
	entry["kind"] = kind
	entry["time_ms"] = Time.get_ticks_msec()
	recent.append(entry)
	while recent.size() > max_recent:
		recent.pop_front()
	moment.emit(kind, entry)


func clear() -> void:
	recent.clear()
