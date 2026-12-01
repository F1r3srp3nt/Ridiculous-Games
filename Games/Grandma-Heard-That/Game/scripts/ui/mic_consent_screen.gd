## Explicit, in-game microphone opt-in shown before the OS permission prompt.
## Declining is a first-class choice: the game is fully playable without a mic.
class_name MicConsentScreen
extends Control

signal decided(enabled: bool)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UiKit.theme()
	var vb := UiKit.modal(self, 780, 0.9)
	vb.add_child(UiKit.label("GRANDMA CAN HEAR YOU.", 42, UiKit.ACCENT, HORIZONTAL_ALIGNMENT_CENTER))
	vb.add_child(UiKit.label("Not your character. YOU. Laugh, scream or yell at the screen and Grandma hears it — and if she's chasing you, it makes her faster.", 22, UiKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER))
	vb.add_child(UiKit.label("Privacy: the microphone is only used to measure loudness, on this device. Nothing is recorded, saved or sent anywhere. It switches off when the game is in the background. You can change this any time in Settings.", 17, UiKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER))
	vb.add_child(UiKit.label("Your device will ask for permission next.", 16, UiKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER))
	var yes := UiKit.button("USE MY MICROPHONE", func(): decided.emit(true), 26, 340)
	var no := UiKit.button("PLAY WITHOUT MIC", func(): decided.emit(false), 22, 280)
	vb.add_child(UiKit.row([yes]))
	vb.add_child(UiKit.row([no]))
	yes.grab_focus.call_deferred()
