## Streamer-facing presentation options shared by Ridiculous Interactive games.
## Plain data; each game decides how to render them.
##
## Part of Ridiculous Interactive Shared/StreamerKit.
class_name StreamerHudOptions
extends RefCounted

## Master switch. Turning it on applies the streamer preset below.
var streamer_mode: bool = false
## Oversized round counter that stays readable in a facecam-cropped layout.
var big_round_counter: bool = false
## Large "reaction meter" visualising the player's microphone.
var reaction_meter: bool = false
## Keep every HUD element inside a centred 9:16 column so vertical
## (Shorts/Reels/TikTok) crops of a landscape recording keep the HUD.
var shorts_safe_framing: bool = false
## Draw faint guides showing the 9:16 crop.
var show_crop_guides: bool = false
## Hide debug/diagnostic overlays.
var hide_debug: bool = true
## Overall HUD scale.
var hud_scale: float = 1.0


func apply_streamer_preset(enabled: bool) -> void:
	streamer_mode = enabled
	big_round_counter = enabled
	reaction_meter = enabled
	hide_debug = true


func to_dict() -> Dictionary:
	return {
		"streamer_mode": streamer_mode,
		"big_round_counter": big_round_counter,
		"reaction_meter": reaction_meter,
		"shorts_safe_framing": shorts_safe_framing,
		"show_crop_guides": show_crop_guides,
		"hide_debug": hide_debug,
		"hud_scale": hud_scale,
	}


static func from_dict(d: Dictionary) -> StreamerHudOptions:
	var o := StreamerHudOptions.new()
	o.streamer_mode = bool(d.get("streamer_mode", o.streamer_mode))
	o.big_round_counter = bool(d.get("big_round_counter", o.big_round_counter))
	o.reaction_meter = bool(d.get("reaction_meter", o.reaction_meter))
	o.shorts_safe_framing = bool(d.get("shorts_safe_framing", o.shorts_safe_framing))
	o.show_crop_guides = bool(d.get("show_crop_guides", o.show_crop_guides))
	o.hide_debug = bool(d.get("hide_debug", o.hide_debug))
	o.hud_scale = clampf(float(d.get("hud_scale", o.hud_scale)), 0.6, 1.6)
	return o


## The rectangle (in viewport pixels) the HUD should occupy.
func hud_rect(viewport_size: Vector2) -> Rect2:
	if not shorts_safe_framing:
		return Rect2(Vector2.ZERO, viewport_size)
	var w := minf(viewport_size.x, viewport_size.y * 9.0 / 16.0)
	return Rect2(Vector2((viewport_size.x - w) * 0.5, 0.0), Vector2(w, viewport_size.y))
