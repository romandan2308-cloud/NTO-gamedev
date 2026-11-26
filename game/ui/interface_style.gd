class_name InterfaceStyle
extends RefCounted

const FONT: FontFile = preload("res://assets/fonts/fredoka-one-cyrillic.ttf")
const SCRIM := Color(0.047, 0.066, 0.086, 0.74)
const BACKDROP := Color(0.063, 0.090, 0.116, 1.0)


static func centered_card(parent: Control, variation: StringName = &"ModalCard") -> PanelContainer:
	var card := PanelContainer.new()
	card.theme_type_variation = variation
	parent.add_child(card)
	card.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	card.grow_vertical = Control.GROW_DIRECTION_BOTH
	return card


static func format_reason(reason: Dictionary) -> String:
	var penalty: float = reason.penalty
	if is_zero_approx(penalty):
		return reason.text
	var points: String = "меньше 0,1" if penalty < 0.05 else "−" + String.num(penalty, 1).replace(".", ",")
	return "%s: %s" % [reason.text, points]
