class_name MusicLoFi
extends VBoxContainer
## The MUSIC tab's LO-FI control, a bitcrusher (decisions.md D296, D297): a LO-FI
## button that turns it on (lit while on), and two readouts - bits and sample
## rate - in the style of an old media player's bitrate boxes, each with an
## arrow either side to step it. It sits in the middle column below the
## equalizer, in two rows, because three did not fit under the equalizer.
##
## **This machine's own**, like volume and the equalizer: nothing is sent, and
## it is kept between runs. Everything goes through `Audio`, which runs the
## crusher and saves the setting; this widget shows what `Audio` reports and listens
## for `Audio.music_lofi_changed`. The rules - which steps exist and what they
## do to the sound - are `LoFiRules`.
##
## The left arrow steps toward the cleaner setting (the bigger number), the
## right arrow toward the cruder one. A readout turns yellow while
## it is crushing the sound: set below clean and LO-FI on.


## The width of a readout's number, in characters: "16" and "44" are the longest
## there are. Held, so a one-digit setting leaves the tab as it is (D457).
const VALUE_CHARS: int = 2

@onready var _on: Button = %LoFiButton
@onready var _bits_box: Control = %BitsBox
@onready var _rate_box: Control = %RateBox
@onready var _bits: Label = %BitsValue
@onready var _rate: Label = %RateValue
@onready var _bits_cleaner: Button = %BitsCleaner
@onready var _bits_cruder: Button = %BitsCruder
@onready var _rate_cleaner: Button = %RateCleaner
@onready var _rate_cruder: Button = %RateCruder


func _ready() -> void:
	_on.tooltip_text = TermTips.fit("Turn the bitcrusher on or off. Only you hear it.")
	_bits_box.tooltip_text = TermTips.fit("Bits per sample. Fewer is cruder.")
	_rate_box.tooltip_text = TermTips.fit("Sample rate in kHz. Lower is more muffled.")
	for button: Button in [_bits_cleaner, _rate_cleaner]:
		button.icon = MusicIcon.texture(MusicIcon.Shape.STEP_DOWN, Color.WHITE)
	for button: Button in [_bits_cruder, _rate_cruder]:
		button.icon = MusicIcon.texture(MusicIcon.Shape.PLAY, Color.WHITE)
	for value: Label in [_bits, _rate]:
		value.custom_minimum_size.x = VALUE_CHARS * CellRow.CELL_WIDTH
	_on.toggled.connect(_on_lofi_button_toggled)
	_bits_cleaner.pressed.connect(_on_bits_cleaner_pressed)
	_bits_cruder.pressed.connect(_on_bits_cruder_pressed)
	_rate_cleaner.pressed.connect(_on_rate_cleaner_pressed)
	_rate_cruder.pressed.connect(_on_rate_cruder_pressed)
	Audio.music_lofi_changed.connect(_show_current)
	_show_current()


# ---------------------------------------------------------------- for tests

func lofi_button() -> Button:
	return _on


func bits_label() -> Label:
	return _bits


func rate_label() -> Label:
	return _rate


## The arrow buttons: `cruder` picks the right one, else the left.
func bits_button(cruder: bool) -> Button:
	if cruder:
		return _bits_cruder
	return _bits_cleaner


func rate_button(cruder: bool) -> Button:
	if cruder:
		return _rate_cruder
	return _rate_cleaner


# ----------------------------------------------------------------- internals

func _show_current() -> void:
	var on: bool = Audio.is_music_lofi_on()
	var bits: int = Audio.music_lofi_bits()
	var rate: int = Audio.music_lofi_rate_khz()
	_on.set_pressed_no_signal(on)
	_bits.text = str(bits)
	_rate.text = str(rate)
	_bits.theme_type_variation = _value_style(on and LoFiRules.crushes_bits(bits))
	_rate.theme_type_variation = _value_style(on and LoFiRules.crushes_rate(rate))
	_bits_cleaner.disabled = bits == LoFiRules.BITS[0]
	_bits_cruder.disabled = bits == LoFiRules.BITS[-1]
	_rate_cleaner.disabled = rate == LoFiRules.RATES_KHZ[0]
	_rate_cruder.disabled = rate == LoFiRules.RATES_KHZ[-1]


func _value_style(crushing: bool) -> StringName:
	if crushing:
		return &"ReadoutValueCrushed"
	return &"ReadoutValue"


func _on_lofi_button_toggled(on: bool) -> void:
	Audio.set_music_lofi_on(on)


func _on_bits_cleaner_pressed() -> void:
	Audio.set_music_lofi_bits(LoFiRules.step(LoFiRules.BITS, Audio.music_lofi_bits(), -1))


func _on_bits_cruder_pressed() -> void:
	Audio.set_music_lofi_bits(LoFiRules.step(LoFiRules.BITS, Audio.music_lofi_bits(), 1))


func _on_rate_cleaner_pressed() -> void:
	Audio.set_music_lofi_rate_khz(LoFiRules.step(LoFiRules.RATES_KHZ, Audio.music_lofi_rate_khz(), -1))


func _on_rate_cruder_pressed() -> void:
	Audio.set_music_lofi_rate_khz(LoFiRules.step(LoFiRules.RATES_KHZ, Audio.music_lofi_rate_khz(), 1))
