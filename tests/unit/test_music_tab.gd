extends GutTest
## The MUSIC tab on screen (docs/music-player-plan.md §3.3 and §3.4, phase M4,
## decisions.md D291): the button and its icon, the icon's click muting, the
## list, double-click, drag and drop, the controls, and the side panel.
##
## A solo StalkleHeads match, so every control is applied at once (the wire is
## test_music_wire.gd's). It plays a short catalog of its own because the real
## music is not in every checkout (D287).


const ScreenScene: PackedScene = preload("res://src/ui/screens/gameplay/gameplay_screen.tscn")

const A: StringName = &"01 A.mp3"
const B: StringName = &"02 B.mp3"
const C: StringName = &"03 C.mp3"
const D: StringName = &"04 D.mp3"
const LONG: StringName = &"05 A Very Long Track Name That Will Not Fit In The Row At All.mp3"
const LENGTH: int = 125_000

var _screen: GameplayScreen
var _session: LocalSession
var _saved_user: UserSettings
var _was_muted: bool = false


func before_each() -> void:
	_saved_user = UserSettings.load_from()
	_was_muted = Audio.is_music_muted()
	var known: UserSettings = UserSettings.load_from()
	known.show_news = true
	known.save_to()


func after_each() -> void:
	Audio.stop_music()
	Audio.set_music_muted(_was_muted)
	_saved_user.save_to()
	Audio.set_music_volume_percent(_saved_user.music_volume_percent)


static func _catalog() -> SoundtrackCatalog:
	var catalog: SoundtrackCatalog = SoundtrackCatalog.new()
	catalog.folder = "res://tests/fixtures/"
	for id: StringName in [A, B, C, D, LONG]:
		catalog.track_ids.append(String(id))
		catalog.lengths_msec.append(LENGTH)
	return catalog


func _start() -> void:
	var settings: GameSettings = GameSettings.new()
	settings.mode = GameMode.Value.STALKLEHEADS
	settings.max_years = 10
	settings.player_count = 1
	settings.rng_seed = 99
	_session = LocalSession.create(settings, FixedContent.for_mode(settings.mode))
	_session.use_soundtrack(_catalog())
	_screen = ScreenScene.instantiate()
	_screen.setup(_session)
	add_child_autofree(_screen)
	add_child_autofree(_session)
	if _screen.news_panel() != null:
		_screen.news_panel().close()


func _tabs() -> MarketTabs:
	return _screen.market_tabs()


func _music() -> MusicTab:
	return _tabs().music_tab()


func _list(values: Array) -> Array[StringName]:
	var typed: Array[StringName] = []
	for value: Variant in values:
		typed.append(StringName(value))
	return typed


func _row_order() -> Array[StringName]:
	var ids: Array[StringName] = []
	for row: MusicTrackRow in _music().rows():
		ids.append(row.track_id())
	return ids


func _click(target: Control, at: Vector2, double: bool = false) -> void:
	var press: InputEventMouseButton = InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.double_click = double
	press.position = at
	target.gui_input.emit(press)


# ------------------------------------------------------------- the icons

# -------------------------------------------------------------- the button

func test_the_icon_in_each_state() -> void:
	var playing: MusicDeck.Status = MusicDeck.Status.PLAYING
	var paused: MusicDeck.Status = MusicDeck.Status.PAUSED
	var stopped: MusicDeck.Status = MusicDeck.Status.STOPPED
	assert_eq(MarketTabs.music_icon_shape(playing), MusicIcon.Shape.PLAY)
	assert_eq(MarketTabs.music_icon_color(playing, false), Palette.TEXT, "white while heard")
	assert_eq(MarketTabs.music_icon_color(playing, true), Palette.TEXT_FAINT, "gray when muted")
	assert_eq(MarketTabs.music_icon_shape(paused), MusicIcon.Shape.PAUSE)
	assert_eq(MarketTabs.music_icon_shape(stopped), MusicIcon.Shape.STOP)
	assert_eq(MarketTabs.music_icon_color(stopped, false), Palette.TEXT_FAINT, "a gray square")


func test_the_button_shows_what_the_music_is_doing() -> void:
	_start()
	Audio.set_music_muted(false)
	var button: Button = _tabs().tab_button(MarketTabs.Tab.MUSIC)
	assert_same(button.icon, MusicIcon.texture(MusicIcon.Shape.STOP, Palette.TEXT_FAINT))
	_session.request_music(GameSession.MusicRequest.PLAY)
	assert_same(button.icon, MusicIcon.texture(MusicIcon.Shape.PLAY, Palette.TEXT))
	Audio.set_music_muted(true)
	assert_same(button.icon, MusicIcon.texture(MusicIcon.Shape.PLAY, Palette.TEXT_FAINT))
	_session.request_music(GameSession.MusicRequest.PAUSE)
	assert_same(button.icon, MusicIcon.texture(MusicIcon.Shape.PAUSE, Palette.TEXT_FAINT))


func test_a_click_on_the_icon_mutes_and_does_not_open_the_tab() -> void:
	_start()
	Audio.set_music_muted(false)
	await wait_process_frames(2)
	var button: Button = _tabs().tab_button(MarketTabs.Tab.MUSIC)
	_click(button, Vector2(button.size.x - 3, button.size.y / 2.0))
	assert_true(Audio.is_music_muted(), "muted")
	assert_eq(_tabs().current_tab(), MarketTabs.Tab.EXCHANGE, "still on the board")
	_click(button, Vector2(button.size.x - 3, button.size.y / 2.0))
	assert_false(Audio.is_music_muted(), "and unmuted")


func test_a_click_on_the_caption_does_not_mute() -> void:
	_start()
	Audio.set_music_muted(false)
	await wait_process_frames(2)
	var button: Button = _tabs().tab_button(MarketTabs.Tab.MUSIC)
	assert_false(_tabs().is_on_music_icon(Vector2(4, 4)))
	_click(button, Vector2(4, button.size.y / 2.0))
	assert_false(Audio.is_music_muted())


func test_the_icon_and_mute_are_one_state() -> void:
	_start()
	Audio.set_music_muted(false)
	_music().mute_button().button_pressed = true
	assert_true(Audio.is_music_muted())
	Audio.set_music_muted(false)
	assert_false(_music().mute_button().button_pressed, "the button follows")


# ------------------------------------------------------------- the page

func test_the_side_panel_stays_open_on_music() -> void:
	_start()
	_tabs().select_tab(MarketTabs.Tab.MUSIC)
	assert_true(_tabs().is_side_open())
	_tabs().select_tab(MarketTabs.Tab.MARKET)
	assert_false(_tabs().is_side_open(), "closed on the other tabs as before")


func test_the_list_is_every_track_last_first() -> void:
	_start()
	_tabs().select_tab(MarketTabs.Tab.MUSIC)
	assert_eq(_row_order(), _list([LONG, D, C, B, A]))
	var row: MusicTrackRow = _music().row_for(B)
	assert_eq(row.name_label().full_text(), "02 B.mp3", "the whole file name")


## The LENGTH heading sits outside the scrolling list, so it ends exactly where
## the times end: over them, not over the scroll bar. Checked with the bar
## hidden (one track fits) and showing (forty do not). decisions.md D331.
func test_the_length_heading_ends_where_the_times_end() -> void:
	_start()
	_tabs().select_tab(MarketTabs.Tab.MUSIC)
	var header: CellRow = _music().header()
	var length_cell: int = header.cell_count() - 1
	var bar: VScrollBar = (_music().get_node("%Scroll") as ScrollContainer).get_v_scroll_bar()

	_session.use_soundtrack(_numbered_tracks(1))
	await wait_process_frames(3)
	assert_false(bar.visible, "one track fits, so no bar")
	assert_eq(roundi(header.cell_right(length_cell)), _right_edge(_first_length()), "bar hidden")

	_session.use_soundtrack(_numbered_tracks(40))
	await wait_process_frames(3)
	assert_true(bar.visible, "forty do not, so the bar shows")
	assert_eq(roundi(header.cell_right(length_cell)), _right_edge(_first_length()), "bar showing")


func _numbered_tracks(count: int) -> SoundtrackCatalog:
	var catalog: SoundtrackCatalog = SoundtrackCatalog.new()
	catalog.folder = "res://tests/fixtures/"
	for number: int in range(1, count + 1):
		catalog.track_ids.append("%02d Track.mp3" % number)
		catalog.lengths_msec.append(LENGTH)
	return catalog


func _first_length() -> Label:
	return _music().rows()[0].get_node("%Length")


func _right_edge(control: Control) -> int:
	return roundi(control.global_position.x + control.size.x)


## The track list's two marks are their sprites, in the accent color, with
## nothing added (D431, D432). What the sprites show is the owner's to draw,
## so no pixel of them is named here.
func test_the_list_marks_are_their_sprites() -> void:
	var pairs: Dictionary[ImageTexture, Texture2D] = {
		MusicTrackRow.play_mark(): MusicTrackRow.PLAY_MARK,
		MusicTrackRow.pause_mark(): MusicTrackRow.PAUSE_MARK,
	}
	for made: ImageTexture in pairs:
		var mark: Image = made.get_image()
		var sprite: Image = pairs[made].get_image()
		assert_eq(mark.get_size(), Vector2i(MusicIcon.SIZE, MusicTrackRow.PLAY_MARK_HEIGHT), "7 by 8")
		assert_eq(sprite.get_size(), mark.get_size())
		for y: int in sprite.get_height():
			for x: int in sprite.get_width():
				if sprite.get_pixel(x, y).a > 0.0:
					assert_eq(mark.get_pixel(x, y), Palette.ACCENT)
				else:
					assert_eq(mark.get_pixel(x, y).a, 0.0)


## The mark is centered in its rect, so the space left over must be even both
## ways or it is drawn half a pixel off the grid, its slanted edges dim (D430).
func test_the_play_mark_lies_on_whole_pixels() -> void:
	_start()
	_tabs().select_tab(MarketTabs.Tab.MUSIC)
	_session.request_music(GameSession.MusicRequest.PLAY)
	await wait_frames(2)
	var rect: TextureRect = _music().row_for(LONG).marker()
	var spare: Vector2i = Vector2i(rect.size) - Vector2i(rect.texture.get_size())
	assert_eq(spare.x % 2, 0, "left to right")
	assert_eq(spare.y % 2, 0, "top to bottom")


func test_the_current_track_carries_its_symbol() -> void:
	_start()
	_tabs().select_tab(MarketTabs.Tab.MUSIC)
	assert_null(_music().row_for(LONG).marker().texture, "nothing while stopped")
	_session.request_music(GameSession.MusicRequest.PLAY)
	assert_same(_music().row_for(LONG).marker().texture, MusicTrackRow.play_mark())
	assert_null(_music().row_for(D).marker().texture)
	_session.request_music(GameSession.MusicRequest.PAUSE)
	assert_same(_music().row_for(LONG).marker().texture, MusicTrackRow.pause_mark())


func test_a_long_name_scrolls_on_hover_in_the_list_and_above_the_controls() -> void:
	_start()
	_tabs().select_tab(MarketTabs.Tab.MUSIC)
	_session.request_music(GameSession.MusicRequest.PLAY)
	await wait_process_frames(2)
	var in_list: MarqueeLabel = _music().row_for(LONG).name_label()
	assert_true(in_list.overflows(), "too long for the row")
	in_list.mouse_entered.emit()
	assert_true(in_list.is_scrolling())
	var now: MarqueeLabel = _music().now_playing_label()
	assert_eq(now.full_text(), String(LONG))
	assert_true(now.overflows(), "too long above the controls")
	now.mouse_entered.emit()
	assert_true(now.is_scrolling())


func test_a_double_click_plays_that_track() -> void:
	_start()
	_tabs().select_tab(MarketTabs.Tab.MUSIC)
	_click(_music().row_for(C), Vector2(5, 5), true)
	assert_eq(_session.music().current(), C)
	assert_eq(_session.music().status(), MusicDeck.Status.PLAYING)


func test_a_single_click_does_not() -> void:
	_start()
	_tabs().select_tab(MarketTabs.Tab.MUSIC)
	_click(_music().row_for(C), Vector2(5, 5))
	assert_eq(_session.music().status(), MusicDeck.Status.STOPPED)


## Drops the row of `dragged` on the lower or upper half of `target`'s, through
## the function Godot calls when the mouse is let go.
func _drop(dragged: StringName, target: StringName, below: bool) -> void:
	await wait_process_frames(2)
	var row: MusicTrackRow = _music().row_for(target)
	assert_gt(row.size.y, 2.0, "set-up: the row is laid out")
	var y: float = 1.0
	if below:
		y = row.size.y - 1.0
	row._drop_data(Vector2(2, y), {MusicTrackRow.DRAG_KEY: String(dragged)})


func test_dropping_below_a_row_moves_the_track_there() -> void:
	_start()
	_tabs().select_tab(MarketTabs.Tab.MUSIC)
	await _drop(LONG, C, true)
	assert_eq(_session.music().order(), _list([D, C, LONG, B, A]))
	assert_eq(_row_order(), _list([D, C, LONG, B, A]), "and the list is redrawn")


func test_dropping_above_a_row_moves_the_track_there() -> void:
	_start()
	_tabs().select_tab(MarketTabs.Tab.MUSIC)
	await _drop(A, LONG, false)
	assert_eq(_session.music().order(), _list([A, LONG, D, C, B]))


func test_dropping_a_row_on_its_own_place_changes_nothing() -> void:
	_start()
	_tabs().select_tab(MarketTabs.Tab.MUSIC)
	await _drop(C, D, true)
	assert_eq(_session.music().order(), _list([LONG, D, C, B, A]))


func test_a_row_accepts_a_track_and_marks_where_it_will_land() -> void:
	_start()
	_tabs().select_tab(MarketTabs.Tab.MUSIC)
	await wait_process_frames(2)
	var row: MusicTrackRow = _music().row_for(C)
	var data: Dictionary = {MusicTrackRow.DRAG_KEY: String(A)}
	assert_true(row._can_drop_data(Vector2(2, row.size.y - 1), data))
	assert_eq(row.drop_edge(), 1, "below")
	assert_true(row._can_drop_data(Vector2(2, 1), data))
	assert_eq(row.drop_edge(), -1, "above")
	assert_false(row._can_drop_data(Vector2(2, 1), {"something": "else"}), "only tracks")


func test_the_transport_buttons() -> void:
	_start()
	_tabs().select_tab(MarketTabs.Tab.MUSIC)
	_music().button(GameSession.MusicRequest.PLAY).pressed.emit()
	assert_eq(_session.music().status(), MusicDeck.Status.PLAYING)
	assert_true(_music().button(GameSession.MusicRequest.PLAY).button_pressed, "PLAY lit")
	_music().button(GameSession.MusicRequest.NEXT).pressed.emit()
	assert_eq(_session.music().current(), D)
	_music().button(GameSession.MusicRequest.BACK).pressed.emit()
	assert_eq(_session.music().current(), LONG)
	_music().button(GameSession.MusicRequest.PAUSE).pressed.emit()
	assert_eq(_session.music().status(), MusicDeck.Status.PAUSED)
	assert_true(_music().button(GameSession.MusicRequest.PAUSE).button_pressed, "PAUSE lit")
	assert_false(_music().button(GameSession.MusicRequest.PLAY).button_pressed)
	_music().button(GameSession.MusicRequest.STOP).pressed.emit()
	assert_eq(_session.music().status(), MusicDeck.Status.STOPPED)


func test_shuffle_from_the_tab() -> void:
	_start()
	_music().shuffle_button().button_pressed = true
	assert_true(_session.music().is_shuffling())
	assert_true(_music().shuffle_button().button_pressed)


func test_the_position_reads_minutes_and_seconds() -> void:
	_start()
	_tabs().select_tab(MarketTabs.Tab.MUSIC)
	_session.request_music(GameSession.MusicRequest.PLAY)
	_session.music_time_shift_msec = 72_000
	await wait_process_frames(2)
	assert_eq(_music().position_label().text, "1:12 / 2:05")


func test_the_volume_slider_is_the_music_setting() -> void:
	_start()
	_music().volume_slider().value = 35
	assert_eq(Audio.music_volume_percent(), 35)
	assert_eq(UserSettings.load_from().music_volume_percent, 35, "saved, the same value as Settings")
	Audio.set_music_volume_percent(60)
	assert_eq(int(_music().volume_slider().value), 60, "and follows it")


func test_an_empty_soundtrack_turns_the_controls_off() -> void:
	_start()
	_session.use_soundtrack(SoundtrackCatalog.new())
	assert_true(_music().button(GameSession.MusicRequest.PLAY).disabled)
	assert_true(_music().shuffle_button().disabled)
	assert_eq(_music().rows().size(), 0)


func test_the_list_scrolls_to_a_new_current_track() -> void:
	_start()
	var many: SoundtrackCatalog = SoundtrackCatalog.new()
	many.folder = "res://tests/fixtures/"
	for number: int in range(1, 41):
		many.track_ids.append("%02d Track.mp3" % number)
		many.lengths_msec.append(LENGTH)
	_session.use_soundtrack(many)
	_tabs().select_tab(MarketTabs.Tab.MUSIC)
	await wait_process_frames(3)
	var scroll: ScrollContainer = _music().get_node("%Scroll")
	_session.request_music(GameSession.MusicRequest.SELECT, &"01 Track.mp3")
	await wait_process_frames(3)
	var at_bottom: int = scroll.scroll_vertical
	assert_gt(at_bottom, 100, "down to the last row")
	_session.request_music(GameSession.MusicRequest.SELECT, &"40 Track.mp3")
	await wait_process_frames(3)
	assert_lt(scroll.scroll_vertical, at_bottom - 100, "and back up to the first")


# ----------------------------------------------------- Main and the speakers

func test_every_match_is_shown_muted_and_the_menu_is_silent() -> void:
	var main: Main = (load("res://src/ui/screens/main/main.tscn") as PackedScene).instantiate()
	add_child_autofree(main)
	var settings: GameSettings = GameSettings.new()
	settings.mode = GameMode.Value.STALKLEHEADS
	settings.max_years = 10
	settings.player_count = 1
	settings.rng_seed = 5
	var session: LocalSession = LocalSession.create(settings, FixedContent.for_mode(settings.mode))
	main._mount_session(session)
	# A sound that is in every checkout, so the speakers have a file to load.
	var real: SoundtrackCatalog = SoundtrackCatalog.new()
	real.folder = "res://assets/audio/"
	real.track_ids.append("bull2.wav")
	real.lengths_msec.append(LENGTH)
	real.loudness_db.append(-10)
	session.use_soundtrack(real)
	Audio.set_music_muted(false)
	main._show_gameplay()
	assert_true(Audio.is_music_muted(), "every match starts muted")
	session.request_music(GameSession.MusicRequest.PLAY)
	assert_eq(Audio.music_path(), "res://assets/audio/bull2.wav", "the speakers follow the deck")
	assert_almost_eq(Audio.music_voice().volume_db, -28.0, 0.001, "at the effects' level (D294)")
	main.show_menu()
	assert_eq(Audio.music_path(), "", "and the title screen is silent")
	main._discard_session(true)


# ------------------------------------------------------ the deck row (D295)

func test_the_lit_button_is_the_decks_state() -> void:
	_start()
	var play: Button = _music().button(GameSession.MusicRequest.PLAY)
	var pause: Button = _music().button(GameSession.MusicRequest.PAUSE)
	var stop: Button = _music().button(GameSession.MusicRequest.STOP)
	assert_true(stop.button_pressed, "a new match is stopped")
	_session.request_music(GameSession.MusicRequest.PLAY)
	assert_true(play.button_pressed)
	assert_false(stop.button_pressed)
	_session.request_music(GameSession.MusicRequest.PAUSE)
	assert_true(pause.button_pressed)
	assert_false(play.button_pressed)
	stop.pressed.emit()
	assert_true(stop.button_pressed)
	assert_false(pause.button_pressed)


func test_pressing_stop_again_keeps_it_lit() -> void:
	_start()
	var stop: Button = _music().button(GameSession.MusicRequest.STOP)
	stop.button_pressed = false
	stop.pressed.emit()
	assert_true(stop.button_pressed)


func test_the_progress_bar_follows_the_track() -> void:
	_start()
	_tabs().select_tab(MarketTabs.Tab.MUSIC)
	await wait_process_frames(2)
	assert_eq(_music().progress_bar().value, 0.0, "stopped: empty")
	_session.request_music(GameSession.MusicRequest.PLAY)
	_session.music_time_shift_msec = 50_000
	await wait_process_frames(2)
	assert_almost_eq(_music().progress_bar().value, 50_000.0 / LENGTH, 0.02)
	assert_eq(_music().progress_bar().mouse_filter, Control.MOUSE_FILTER_IGNORE, "it shows; it cannot be dragged")


func test_the_speaker_is_crossed_out_while_muted() -> void:
	_start()
	Audio.set_music_muted(false)
	var mute: Button = _music().mute_button()
	assert_same(mute.icon, MusicIcon.texture(MusicIcon.Shape.SPEAKER, Color.WHITE))
	mute.button_pressed = true
	assert_same(mute.icon, MusicIcon.as_drawn(MusicIcon.Shape.MUTED))
	assert_lt(_music().volume_slider().modulate.a, 1.0, "the slider dims")
	Audio.set_music_muted(false)
	assert_same(mute.icon, MusicIcon.texture(MusicIcon.Shape.SPEAKER, Color.WHITE))
	assert_eq(_music().volume_slider().modulate.a, 1.0)


## Every symbol is a sprite, used as drawn (D431): each of its pixels is in
## the texture, in the color asked for, and nothing is added.
func test_each_symbol_is_its_sprite() -> void:
	for shape: MusicIcon.Shape in MusicIcon.SPRITES:
		var sprite: Image = MusicIcon.SPRITES[shape].get_image()
		var made: Image = MusicIcon.texture(shape, Palette.TEXT).get_image()
		assert_eq(made.get_size(), sprite.get_size(), "shape %d" % shape)
		for y: int in sprite.get_height():
			for x: int in sprite.get_width():
				var drawn: bool = sprite.get_pixel(x, y).a > 0.0
				assert_eq(made.get_pixel(x, y).a > 0.0, drawn, "shape %d at %d, %d" % [shape, x, y])


## LO-FI's left arrow is PLAY mirrored, in the same columns as PLAY (D431).
func test_the_left_step_arrow_is_play_turned_round() -> void:
	var play: Rect2i = MusicIcon.image_of(MusicIcon.Shape.PLAY).get_used_rect()
	var left: Rect2i = MusicIcon.image_of(MusicIcon.Shape.STEP_DOWN).get_used_rect()
	# Each is read from its own drawn box: where the box sits in the sprite is
	# the drawing's business, but no column of it may be lost.
	assert_eq(left.size, play.size, "nothing cut off")
	assert_eq(left.position.y, play.position.y, "at the same height")
	for y: int in MusicIcon.image_of(MusicIcon.Shape.PLAY).get_height():
		for x: int in play.size.x:
			assert_eq(
				MusicIcon.is_lit(MusicIcon.Shape.STEP_DOWN, left.position.x + x, y),
				MusicIcon.is_lit(MusicIcon.Shape.PLAY, play.end.x - 1 - x, y),
			)
