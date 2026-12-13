class_name HoverTrial
extends RefCounted
## A TRIAL, to be removed once the owner has chosen (decisions.md D426): F2
## switches the color a clickable row lights in, between the green fill (look
## A, the one in the Theme) and the dimmer band a selected line has (look B).
##
## It changes the fill of the Theme's hover styles while the game runs, so
## every lit row and the event box follow at once. Nothing is saved: a new
## run starts on the green fill.

## The Theme's hover styles for rows and the event box.
const STYLES: Array[StringName] = [
	&"TableLineHover", &"TableRowHover", &"CardHover", &"HeaderCardHover", &"PanelHover",
]
## Look A: the fill a sortable heading has under the mouse.
const FILL: Color = Color(0.18431373, 0.41960785, 0.29803923, 1)
## Look B: the band a selected line has.
const BAND: Color = Color(0.23529412, 0.3137255, 0.28235295, 1)
const SWITCH_KEY: Key = KEY_F2
## The game's one Theme. Every screen loads this same file, so a change here
## shows everywhere.
const THEME: Theme = preload("res://assets/themes/stalks_theme.tres")


static func is_band() -> bool:
	return _box(STYLES[0]).bg_color.is_equal_approx(BAND)


static func show_band(band: bool) -> void:
	for style: StringName in STYLES:
		_box(style).bg_color = BAND if band else FILL


static func switch_look() -> void:
	show_band(not is_band())


static func _box(style: StringName) -> StyleBoxFlat:
	return THEME.get_stylebox(&"panel", style) as StyleBoxFlat
