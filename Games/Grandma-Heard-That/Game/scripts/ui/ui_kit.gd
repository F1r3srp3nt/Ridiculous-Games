## Shared look & helpers for all UI (built in code — no theme files to drift).
## Palette: midnight purple background, warm "night-light" yellow accents,
## Grandma-cardigan pink for danger.
class_name UiKit
extends RefCounted

const BG := Color(0.07, 0.05, 0.1, 0.92)
const PANEL := Color(0.12, 0.09, 0.16, 0.88)
const ACCENT := Color(1.0, 0.82, 0.3)
const PINK := Color(1.0, 0.45, 0.6)
const DANGER := Color(1.0, 0.3, 0.25)
const TEXT := Color(0.96, 0.93, 0.88)
const MUTED := Color(0.7, 0.66, 0.75)
const OK := Color(0.45, 0.95, 0.55)

static var _theme: Theme
static var _font: Font


static func font() -> Font:
	if _font == null:
		var sf := SystemFont.new()
		sf.font_names = PackedStringArray(["Arial Rounded MT Bold", "Avenir Next", "Helvetica Neue", "Roboto", "Arial", "sans-serif"])
		sf.font_weight = 800
		sf.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		_font = sf
	return _font


static func theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = 24
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_outline_color", "Label", Color(0, 0, 0, 0.8))
	t.set_constant("outline_size", "Label", 6)
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(18)
		sb.content_margin_left = 22
		sb.content_margin_right = 22
		sb.content_margin_top = 12
		sb.content_margin_bottom = 12
		sb.border_color = ACCENT
		match state:
			"normal":
				sb.bg_color = Color(0.2, 0.14, 0.26)
				sb.set_border_width_all(2)
			"hover", "focus":
				sb.bg_color = Color(0.3, 0.2, 0.36)
				sb.set_border_width_all(3)
			"pressed":
				sb.bg_color = ACCENT.darkened(0.3)
				sb.set_border_width_all(3)
			"disabled":
				sb.bg_color = Color(0.15, 0.13, 0.17)
				sb.border_color = Color(0.3, 0.3, 0.3)
				sb.set_border_width_all(1)
		t.set_stylebox(state, "Button", sb)
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", ACCENT)
	t.set_color("font_pressed_color", "Button", Color(0.1, 0.05, 0.1))
	t.set_color("font_focus_color", "Button", ACCENT)
	t.set_font_size("font_size", "Button", 28)
	var panel := StyleBoxFlat.new()
	panel.bg_color = PANEL
	panel.set_corner_radius_all(24)
	panel.border_color = Color(1, 1, 1, 0.08)
	panel.set_border_width_all(2)
	panel.content_margin_left = 28
	panel.content_margin_right = 28
	panel.content_margin_top = 22
	panel.content_margin_bottom = 22
	t.set_stylebox("panel", "PanelContainer", panel)
	var track := StyleBoxFlat.new()
	track.bg_color = Color(1, 1, 1, 0.12)
	track.set_corner_radius_all(8)
	track.content_margin_top = 6
	track.content_margin_bottom = 6
	t.set_stylebox("slider", "HSlider", track)
	var fill := track.duplicate()
	fill.bg_color = ACCENT
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	var bar_bg := StyleBoxFlat.new()
	bar_bg.bg_color = Color(0, 0, 0, 0.45)
	bar_bg.set_corner_radius_all(6)
	t.set_stylebox("background", "ProgressBar", bar_bg)
	var bar_fill := StyleBoxFlat.new()
	bar_fill.bg_color = ACCENT
	bar_fill.set_corner_radius_all(6)
	t.set_stylebox("fill", "ProgressBar", bar_fill)
	t.set_color("font_color", "CheckButton", TEXT)
	t.set_font_size("font_size", "CheckButton", 24)
	_theme = t
	return t


static func label(text: String, size: int = 24, color: Color = TEXT, align: int = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.horizontal_alignment = align
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func button(text: String, on_pressed: Callable, size: int = 28, min_width: float = 300.0) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", size)
	b.custom_minimum_size = Vector2(min_width, 64)
	b.focus_mode = Control.FOCUS_ALL
	b.pressed.connect(func(): Audio.play_ui("ui_click"); on_pressed.call())
	return b


static func bar(color: Color, height: float = 16.0) -> ProgressBar:
	var p := ProgressBar.new()
	p.show_percentage = false
	p.min_value = 0.0
	p.max_value = 1.0
	p.custom_minimum_size = Vector2(0, height)
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	fill.set_corner_radius_all(6)
	p.add_theme_stylebox_override("fill", fill)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


static func slider(value: float, on_change: Callable, min_v: float = 0.0, max_v: float = 1.0, step: float = 0.05) -> HSlider:
	var s := HSlider.new()
	s.min_value = min_v
	s.max_value = max_v
	s.step = step
	s.value = value
	s.custom_minimum_size = Vector2(320, 40)
	s.value_changed.connect(on_change)
	return s


static func toggle(text: String, value: bool, on_change: Callable) -> CheckButton:
	var c := CheckButton.new()
	c.text = text
	c.button_pressed = value
	c.toggled.connect(func(v): Audio.play_ui("ui_click"); on_change.call(v))
	return c


## Full-screen dim background with a centred panel holding a VBox. Returns the VBox.
static func modal(parent: Control, width: float = 760.0, dim: float = 0.7) -> VBoxContainer:
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.0, 0.04, dim)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(width, 0)
	center.add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(width - 60, 0)
	panel.add_child(scroll)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(vb)
	# Size the scroll area to its content, capped to the screen height. (A
	# ScrollContainer has no height of its own, and the content's minimum size
	# is only known once labels have a width.)
	var fit := func():
		if not is_instance_valid(scroll):
			return
		var max_h := parent.get_viewport_rect().size.y - 90.0
		scroll.custom_minimum_size.y = minf(vb.get_combined_minimum_size().y, max_h)
	vb.minimum_size_changed.connect(fit)
	fit.call_deferred()
	return vb


static func row(children: Array, separation: int = 16) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", separation)
	for c in children:
		h.add_child(c)
	return h


static func format_time(seconds: float) -> String:
	if seconds < 0.0:
		return "--:--"
	return "%d:%04.1f" % [int(seconds) / 60, fmod(seconds, 60.0)]
