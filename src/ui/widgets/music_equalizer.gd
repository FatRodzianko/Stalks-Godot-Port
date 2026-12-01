class_name MusicEqualizer
extends VBoxContainer
## The MUSIC tab's equalizer (docs/music-player-plan.md §3.9, decisions.md
## D293): ON, a list of presets, and ten bands the player drags up and down,
## in the middle column below the level meter.
##
## **This machine's own**, like volume: nothing is sent, and the setting is
## kept between runs. Everything goes through `Audio`, which owns the effect
## on the Music bus and saves it; this widget only shows what `Audio` reports
## and listens for `Audio.music_equalizer_changed`.
##
## **The bands are drawn, not ten sliders.** Ten `VSlider`s with the theme's
## grabbers do not fit in a column 116 px wide. The `%Bands` control is drawn
## through its `draw` signal and takes the mouse through its `gui_input`
## signal: press or drag on a band to set it, whole decibels from -12 at the
## bottom to +12 at the top (`EqualizerCurve`). Dragging sweeps across bands,
## as on a hardware equalizer. A drag is applied as it moves and saved when
## the button is let go, so the settings file is not written every frame.
##
## **"Flat" is how to reset**, so there is no separate RESET button.


@onready var _on: Button = %OnButton
@onready var _presets: OptionButton = %PresetList
@onready var _bands: Control = %Bands

var _dragging: bool = false


func _ready() -> void:
	_on.tooltip_text = TermTips.fit("Turn the equalizer on or off.")
	_presets.tooltip_text = TermTips.fit("Equalizer presets. Flat resets every band.")
	for name_text: String in EqualizerCurve.PRESET_NAMES:
		_presets.add_item(name_text)
	_on.toggled.connect(_on_on_button_toggled)
	_presets.item_selected.connect(_on_preset_list_item_selected)
	_bands.draw.connect(_on_bands_draw)
	_bands.gui_input.connect(_on_bands_gui_input)
	Audio.music_equalizer_changed.connect(_show_current)
	_show_current()


## Turns the equalizer on or off, as the ON button does. For tests.
func on_button() -> Button:
	return _on


func preset_list() -> OptionButton:
	return _presets


## The drawn bands. For tests, which press on them.
func bands() -> Control:
	return _bands


## The band under a point on the bands, or -1.
func band_at(x: float) -> int:
	if _bands.size.x <= 0.0 or x < 0.0 or x >= _bands.size.x:
		return -1
	return int(x / (_bands.size.x / EqualizerCurve.BANDS))


func _show_current() -> void:
	_on.set_pressed_no_signal(Audio.is_music_equalizer_on())
	var matching: int = EqualizerCurve.preset_matching(Audio.music_equalizer_gains())
	_presets.select(matching)
	_bands.queue_redraw()


func _on_on_button_toggled(on: bool) -> void:
	Audio.set_music_equalizer_on(on)


func _on_preset_list_item_selected(index: int) -> void:
	Audio.set_music_equalizer_gains(EqualizerCurve.preset(index))


func _on_bands_gui_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click != null and click.button_index == MOUSE_BUTTON_LEFT:
		_dragging = click.pressed
		if click.pressed:
			_set_band_at(click.position, false)
		else:
			Audio.set_music_equalizer_gains(Audio.music_equalizer_gains())
		_bands.accept_event()
		return
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion == null:
		return
	var band: int = band_at(motion.position.x)
	if band >= 0:
		var gain: int = Audio.music_equalizer_gains()[band]
		_bands.tooltip_text = TermTips.fit("%s: %+d dB. Drag to set." % [EqualizerCurve.center_text(band), gain])
	if _dragging:
		_set_band_at(motion.position, false)


## Sets the band under `at` to the gain its height stands for. Saved only when
## `save`; a drag saves once, on release.
func _set_band_at(at: Vector2, save: bool) -> void:
	var band: int = band_at(at.x)
	if band < 0:
		return
	var gains: Array[int] = Audio.music_equalizer_gains()
	var gain: int = EqualizerCurve.gain_at(at.y, _bands.size.y)
	if gains[band] == gain:
		return
	gains[band] = gain
	Audio.set_music_equalizer_gains(gains, save)


func _on_bands_draw() -> void:
	var width: float = _bands.size.x
	var height: float = _bands.size.y
	if width <= 0.0 or height <= 0.0:
		return
	var column: float = width / EqualizerCurve.BANDS
	var zero_y: float = floorf(EqualizerCurve.y_of(0, height - 1.0))
	_bands.draw_rect(Rect2(0.0, zero_y, width, 1.0), Palette.BORDER)
	var on: bool = Audio.is_music_equalizer_on()
	var fill: Color = Palette.TEXT_FAINT
	var knob: Color = Palette.TEXT_MUTED
	if on:
		fill = Palette.ACCENT_DIM
		knob = Palette.ACCENT
	var gains: Array[int] = Audio.music_equalizer_gains()
	for band: int in EqualizerCurve.BANDS:
		var bar_width: float = maxf(floorf(column) - 2.0, 1.0)
		var x: float = floorf(band * column + (column - bar_width) / 2.0)
		_bands.draw_rect(Rect2(x + floorf(bar_width / 2.0), 0.0, 1.0, height), Palette.SURFACE_RAISED)
		var y: float = floorf(EqualizerCurve.y_of(gains[band], height - 2.0))
		var top: float = minf(y, zero_y)
		_bands.draw_rect(Rect2(x, top, bar_width, absf(y - zero_y) + 1.0), fill)
		_bands.draw_rect(Rect2(x, y, bar_width, 2.0), knob)
