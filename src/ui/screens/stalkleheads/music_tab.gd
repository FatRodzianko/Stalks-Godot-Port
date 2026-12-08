class_name MusicTab
extends VBoxContainer
## The MUSIC tab (docs/music-player-plan.md §3.3 and §3.4, decisions.md D291):
## the soundtrack's list on top and the player's controls below, laid out as
## the owner drew it - three columns, with the side panel open on the right as
## on EXCHANGE, and a narrow middle column for the level meter, the
## equalizer and LO-FI.
##
## **The deck under the list** (D295): the track's name and time, a progress
## bar that only shows (it cannot be dragged), and one row of square symbol
## buttons - back, play, pause, stop, next, shuffle, mute - with the volume
## slider. The button for the deck's state (play, pause or stop) stays lit.
##
## **It decides nothing.** It draws the session's `MusicDeck` and sends every
## control out as `music_requested`, which reaches `GameSession.request_music`
## through `MarketTabs` and `GameplayScreen`. On a client the deck changes when
## the host answers, and `refresh` is called again; only a drag shows at once,
## and the session does that.
##
## **Volume and mute are this machine's own** and go straight to `Audio`. The
## Volume slider is the same value as the Settings panel's Music row, and the
## speaker button the same state as the tab's icon (`Audio.music_mute_changed` keeps them all
## in step).


## A control was used: `kind` is a `GameSession.MusicRequest`, `track_id` is for
## SELECT and MOVE, `value` is MOVE's index or SHUFFLE's 1 or 0.
signal music_requested(kind: int, track_id: StringName, value: int)


## How visible the volume slider is while the music is muted.
const MUTED_SLIDER_ALPHA: float = 0.45

const TrackRowScene: PackedScene = preload("res://src/ui/widgets/music_track_row.tscn")


var _deck: MusicDeck = null

## Returns the music's clock in milliseconds: the session's `music_now_msec`.
var _clock: Callable = Callable()

var _rows: Dictionary[StringName, MusicTrackRow] = {}

## The track the list last scrolled to, so it scrolls only when that changes
## and leaves the player's own scrolling alone otherwise.
var _shown_current: StringName = &""

## The list owes a scroll to the current track. Paid in `_process`, once the
## tab is showing and laid out: scrolling a hidden list, whose size is zero,
## puts the row in the wrong place.
var _scroll_pending: bool = false

@onready var _scroll: ScrollContainer = %Scroll
@onready var _header_slot: MarginContainer = %HeaderSlot
@onready var _header: CellRow = %Header
@onready var _row_list: VBoxContainer = %Rows
@onready var _now_playing: MarqueeLabel = %NowPlaying
@onready var _position: Label = %Position
@onready var _back: Button = %BackButton
@onready var _play: Button = %PlayButton
@onready var _pause: Button = %PauseButton
@onready var _stop: Button = %StopButton
@onready var _next: Button = %NextButton
@onready var _shuffle: Button = %ShuffleButton
@onready var _progress: ProgressBar = %Progress
@onready var _volume: HSlider = %VolumeSlider
@onready var _volume_value: Label = %VolumeValue
@onready var _mute: Button = %MuteButton
@onready var _meter_slot: Control = %MeterSlot
@onready var _equalizer_slot: Control = %EqualizerSlot
@onready var _meter: MusicMeter = %Meter
@onready var _equalizer: MusicEqualizer = %Equalizer
@onready var _lofi: MusicLoFi = %LoFi


func _ready() -> void:
	# The list's heading line: the track row's own columns (D371).
	_header.configure(MusicTrackRow.WIDTHS, [CellRow.LEFT, CellRow.LEFT, CellRow.RIGHT])
	_header.show_as_header(["", "TRACK", "LENGTH"])
	# White, so the theme's MusicButton colors tint them by state.
	_back.icon = MusicIcon.texture(MusicIcon.Shape.BACK, Color.WHITE)
	_play.icon = MusicIcon.texture(MusicIcon.Shape.PLAY, Color.WHITE)
	_pause.icon = MusicIcon.texture(MusicIcon.Shape.PAUSE, Color.WHITE)
	_stop.icon = MusicIcon.texture(MusicIcon.Shape.STOP, Color.WHITE)
	_next.icon = MusicIcon.texture(MusicIcon.Shape.NEXT, Color.WHITE)
	_shuffle.icon = MusicIcon.texture(MusicIcon.Shape.SHUFFLE, Color.WHITE)
	_back.tooltip_text = TermTips.fit("Back: the start of this track, or the one before.")
	_play.tooltip_text = TermTips.fit("Play")
	_pause.tooltip_text = TermTips.fit("Pause")
	_stop.tooltip_text = TermTips.fit("Stop")
	_next.tooltip_text = TermTips.fit("Next track")
	_shuffle.tooltip_text = TermTips.fit("Shuffle: green when on. Everyone shares it.")
	_mute.tooltip_text = TermTips.fit("Mute the music. Only for you.")
	_back.pressed.connect(_on_back_pressed)
	_play.pressed.connect(_on_play_pressed)
	_pause.pressed.connect(_on_pause_pressed)
	_stop.pressed.connect(_on_stop_pressed)
	_next.pressed.connect(_on_next_pressed)
	_shuffle.toggled.connect(_on_shuffle_toggled)
	_volume.value_changed.connect(_on_volume_changed)
	_mute.toggled.connect(_on_mute_toggled)
	Audio.music_volume_changed.connect(_on_audio_music_volume_changed)
	Audio.music_mute_changed.connect(_on_audio_music_mute_changed)
	_show_volume(Audio.music_volume_percent())
	_show_mute(Audio.is_music_muted())
	# The list reserves its scrollbar's width whether or not it is showing
	# (decisions.md D174), and the TRACK / LENGTH header stands outside the list,
	# so it is inset by exactly that much to keep LENGTH over the times (D331).
	var bar: VScrollBar = _scroll.get_v_scroll_bar()
	if bar != null:
		_header_slot.add_theme_constant_override("margin_right", int(bar.get_combined_minimum_size().x))


func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	_show_position()
	if _scroll_pending and _scroll.size.y > 0.0:
		_scroll_pending = false
		_scroll_to_current()


## The deck to draw and the clock to read its position by. Set once.
func set_music(deck: MusicDeck, clock: Callable) -> void:
	_deck = deck
	_clock = clock
	refresh()


## Draws the deck as it is now: called whenever the session says it changed.
func refresh() -> void:
	if _deck == null:
		return
	var order: Array[StringName] = _deck.order()
	for index: int in order.size():
		var track_id: StringName = order[index]
		var row: MusicTrackRow = _rows.get(track_id, null)
		if row == null:
			row = TrackRowScene.instantiate()
			_row_list.add_child(row)
			row.play_requested.connect(_on_row_play_requested)
			row.dropped_on.connect(_on_row_dropped_on)
			_rows[track_id] = row
		_row_list.move_child(row, index)
		row.set_position_in_list(index)
		row.show_track(track_id, _deck.catalog().length_msec(track_id), _marker_for(track_id))
	for track_id: StringName in _rows.keys():
		if not order.has(track_id):
			_rows[track_id].queue_free()
			_rows.erase(track_id)

	var empty: bool = _deck.is_empty()
	for button: Button in [_back, _play, _pause, _stop, _next]:
		button.disabled = empty
	_shuffle.disabled = empty
	_now_playing.set_full_text(String(_deck.current()))
	_play.set_pressed_no_signal(_deck.status() == MusicDeck.Status.PLAYING)
	_pause.set_pressed_no_signal(_deck.status() == MusicDeck.Status.PAUSED)
	_stop.set_pressed_no_signal(not empty and _deck.status() == MusicDeck.Status.STOPPED)
	_shuffle.set_pressed_no_signal(_deck.is_shuffling())
	_show_position()
	if _deck.current() != _shown_current:
		_shown_current = _deck.current()
		_scroll_pending = true


## The level meter (D292) and the slot it sits in. For tests.
func meter() -> MusicMeter:
	return _meter


func meter_slot() -> Control:
	return _meter_slot


## The equalizer (D293) and its slot. For tests.
func equalizer() -> MusicEqualizer:
	return _equalizer


func equalizer_slot() -> Control:
	return _equalizer_slot


## LO-FI (D296). For tests.
func lofi() -> MusicLoFi:
	return _lofi


# ---------------------------------------------------------------- for tests

func header() -> CellRow:
	return _header


func rows() -> Array[MusicTrackRow]:
	var out: Array[MusicTrackRow] = []
	for child: Node in _row_list.get_children():
		var row: MusicTrackRow = child as MusicTrackRow
		if row != null and not row.is_queued_for_deletion():
			out.append(row)
	return out


func row_for(track_id: StringName) -> MusicTrackRow:
	return _rows.get(track_id, null)


func button(kind: GameSession.MusicRequest) -> Button:
	match kind:
		GameSession.MusicRequest.BACK:
			return _back
		GameSession.MusicRequest.PLAY:
			return _play
		GameSession.MusicRequest.PAUSE:
			return _pause
		GameSession.MusicRequest.STOP:
			return _stop
		GameSession.MusicRequest.NEXT:
			return _next
	return null


func shuffle_button() -> Button:
	return _shuffle


func progress_bar() -> ProgressBar:
	return _progress


func volume_slider() -> HSlider:
	return _volume


func mute_button() -> Button:
	return _mute


func now_playing_label() -> MarqueeLabel:
	return _now_playing


func position_label() -> Label:
	return _position


# ----------------------------------------------------------------- internals

func _marker_for(track_id: StringName) -> int:
	if track_id != _deck.current():
		return -1
	match _deck.status():
		MusicDeck.Status.PLAYING:
			return MusicIcon.Shape.PLAY
		MusicDeck.Status.PAUSED:
			return MusicIcon.Shape.PAUSE
	return -1


## Brings the current track into view.
func _scroll_to_current() -> void:
	var row: MusicTrackRow = _rows.get(_shown_current, null)
	if row != null and is_instance_valid(row):
		_scroll.ensure_control_visible(row)


func _show_position() -> void:
	if _deck == null or not _clock.is_valid():
		return
	var length: int = _deck.catalog().length_msec(_deck.current())
	var at: int = _deck.position_msec(int(_clock.call()))
	_position.text = "%s / %s" % [SoundtrackCatalog.format_time(at), SoundtrackCatalog.format_time(length)]
	_progress.value = 0.0
	if length > 0 and _deck.status() != MusicDeck.Status.STOPPED:
		_progress.value = clampf(float(at) / length, 0.0, 1.0)


func _show_volume(percent: int) -> void:
	_volume.set_value_no_signal(percent)
	_volume_value.text = "%d%%" % percent


func _on_back_pressed() -> void:
	music_requested.emit(GameSession.MusicRequest.BACK, &"", 0)


func _on_play_pressed() -> void:
	music_requested.emit(GameSession.MusicRequest.PLAY, &"", 0)
	refresh()


func _on_pause_pressed() -> void:
	music_requested.emit(GameSession.MusicRequest.PAUSE, &"", 0)
	refresh()


func _on_stop_pressed() -> void:
	music_requested.emit(GameSession.MusicRequest.STOP, &"", 0)
	refresh()


func _on_next_pressed() -> void:
	music_requested.emit(GameSession.MusicRequest.NEXT, &"", 0)


## The button shows the host's answer, not the click: put it back until then.
func _on_shuffle_toggled(on: bool) -> void:
	_shuffle.set_pressed_no_signal(not on)
	music_requested.emit(GameSession.MusicRequest.SHUFFLE, &"", int(on))
	refresh()


func _on_row_play_requested(track_id: StringName) -> void:
	music_requested.emit(GameSession.MusicRequest.SELECT, track_id, 0)


## A row dropped on another: the index it lands at, counted in the list as it
## will be after the move (`MusicDeck.move`).
func _on_row_dropped_on(dragged_id: StringName, target_id: StringName, below: bool) -> void:
	if _deck == null or dragged_id == target_id:
		return
	var order: Array[StringName] = _deck.order()
	var from: int = order.find(dragged_id)
	var to: int = order.find(target_id)
	if from < 0 or to < 0:
		return
	if below:
		to += 1
	if from < to:
		to -= 1
	if to == from:
		return
	music_requested.emit(GameSession.MusicRequest.MOVE, dragged_id, to)


func _on_volume_changed(value: float) -> void:
	Audio.set_music_volume_percent(int(value))


func _on_audio_music_volume_changed(percent: int) -> void:
	_show_volume(percent)


func _on_mute_toggled(on: bool) -> void:
	Audio.set_music_muted(on)
	_show_mute(on)


func _on_audio_music_mute_changed(muted: bool) -> void:
	_show_mute(muted)


## The speaker, crossed out in red while muted, and the volume slider dimmed.
## The button stays pressed while muted, but its pressed look is its normal
## one (the theme's MuteButton): the icon says it, and a lit button would read
## as "on".
func _show_mute(muted: bool) -> void:
	_mute.set_pressed_no_signal(muted)
	_volume.modulate.a = 1.0
	if muted:
		_volume.modulate.a = MUTED_SLIDER_ALPHA
		_mute.icon = MusicIcon.texture(MusicIcon.Shape.MUTED, Palette.TEXT_FAINT, Palette.DANGER)
	else:
		_mute.icon = MusicIcon.texture(MusicIcon.Shape.SPEAKER, Color.WHITE)
