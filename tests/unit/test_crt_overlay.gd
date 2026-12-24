extends GutTest
## The optional CRT effect.
##
## **What a test can and cannot reach here.** How it looks is not checkable:
## the suite runs headless, nothing is rendered, and the shader is never even
## compiled. Judging the picture is a manual step and is written up as one in
## docs/manual-testing.md; `tools/crt_shot.gd` and `tools/crt_compare.gd` are
## how it is measured.
##
## What these cover is everything around the shader. The effect is a material
## on the control that shows the game (decisions.md D96), so the question is
## whether that material goes on and comes off at the right times — and above
## all whether a screen change switches it off, which is the mistake the
## development overlay's deliberate hiding invites.


const StageScene: PackedScene = preload("res://src/ui/stage.tscn")
const PanelScene: PackedScene = preload("res://src/ui/widgets/settings_panel.tscn")

## What was in the real settings file before a test that has to write to it.
## Restored afterwards, so running the suite does not change how the game
## looks next time it is started by hand.
var _saved: UserSettings


## Keeps what was there, then puts the setting in a known state.
##
## **The known state is the point, and leaving it out was a real bug.** These
## tests share one real settings file with the game, so without this they
## inherit whatever the last run on this machine happened to leave. That is
## invisible until it bites: if the effect is already on, the settings panel
## opens with its box already ticked, and
## `test_the_settings_tick_box_turns_it_on_and_remembers` then ticks a ticked
## box — which changes nothing, emits no signal, and fails an assertion that
## has nothing wrong with it. It passed for a day and failed the moment a
## developer tool left the effect switched on.
func before_each() -> void:
	_saved = UserSettings.load_from()

	var known: UserSettings = UserSettings.load_from()
	known.crt_effect = false
	known.colorblind_mode = false
	known.jiggle_physics = false
	known.jiggle_amount = UserSettings.DEFAULT_JIGGLE_AMOUNT
	known.save_to()


func after_each() -> void:
	_saved.save_to()


func _overlay_on(target: CanvasItem) -> CrtOverlay:
	var overlay: CrtOverlay = CrtOverlay.new()
	overlay.target = target
	add_child_autofree(overlay)
	return overlay


func _something_to_draw_on() -> ColorRect:
	var rect: ColorRect = ColorRect.new()
	add_child_autofree(rect)
	return rect


func _stage() -> Stage:
	var stage: Stage = StageScene.instantiate()
	add_child_autofree(stage)
	return stage


func test_an_overlay_starts_switched_off() -> void:
	assert_false(_overlay_on(_something_to_draw_on()).is_enabled())


func test_switching_it_on_puts_the_shader_on_its_target() -> void:
	var rect: ColorRect = _something_to_draw_on()
	var overlay: CrtOverlay = _overlay_on(rect)

	overlay.enable(true)

	assert_true(overlay.is_enabled())
	assert_eq(rect.material, CrtOverlay.MATERIAL, "the effect is the material")


func test_switching_it_off_takes_the_shader_away_again() -> void:
	# Not merely hidden. A material left on would keep costing a full-screen
	# pass every frame for a player who turned the effect off.
	var rect: ColorRect = _something_to_draw_on()
	var overlay: CrtOverlay = _overlay_on(rect)

	overlay.enable(true)
	overlay.enable(false)

	assert_null(rect.material)


## The fault this catches is invisible and shipped twice.
##
## A `CanvasItem`'s `texture_filter` overrides the `filter_linear` hint on the
## shader's own sampler. Left on nearest, the shader samples nearest whatever
## it asks for, and its edge reconstruction — which works by nudging where it
## reads from — does nothing at all. The picture still looks like a reasonable
## pixel-art upscale, just with a stair-step in every line the tube bends, so
## nothing announces that half the shader is inert.
func test_the_effect_switches_the_target_to_linear_sampling() -> void:
	var rect: ColorRect = _something_to_draw_on()
	var overlay: CrtOverlay = _overlay_on(rect)

	overlay.enable(true)

	assert_eq(rect.texture_filter, CanvasItem.TEXTURE_FILTER_LINEAR)


func test_turning_it_off_puts_nearest_sampling_back() -> void:
	# With no effect the target draws the picture itself at a whole multiple,
	# where there is nothing to interpolate and linear would only soften it.
	var rect: ColorRect = _something_to_draw_on()
	var overlay: CrtOverlay = _overlay_on(rect)

	overlay.enable(true)
	overlay.enable(false)

	assert_eq(rect.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST)


func test_an_overlay_with_nothing_to_draw_on_is_harmless() -> void:
	var overlay: CrtOverlay = CrtOverlay.new()
	add_child_autofree(overlay)

	overlay.enable(true)

	assert_true(overlay.is_enabled(), "it still remembers what was asked for")


func test_the_group_reaches_it_without_knowing_where_it_is() -> void:
	var rect: ColorRect = _something_to_draw_on()
	var overlay: CrtOverlay = _overlay_on(rect)

	CrtOverlay.apply(get_tree(), true)
	assert_true(overlay.is_enabled(), "switched on through the group")

	CrtOverlay.apply(get_tree(), false)
	assert_false(overlay.is_enabled())


func test_applying_with_no_overlay_in_the_tree_is_harmless() -> void:
	# A widget built on its own in a test has no overlay above it, and the
	# settings panel is one of those.
	CrtOverlay.apply(get_tree(), true)
	pass_test("nothing to switch, and nothing broke")


func test_it_hangs_from_the_control_that_shows_the_picture() -> void:
	# Not from a rectangle in front of the game, which is what it used to be.
	# It also proves the game builds one at all.
	var stage: Stage = _stage()

	assert_not_null(stage.crt_overlay(), "the game builds one")
	if stage.crt_overlay() == null:
		return
	assert_eq(stage.crt_overlay().target, stage.screen_control())


func test_the_game_switches_it_to_whatever_was_saved() -> void:
	var asked_for: UserSettings = UserSettings.load_from()
	asked_for.crt_effect = true
	asked_for.save_to()

	assert_true(_stage().crt_overlay().is_enabled())


func test_a_screen_change_does_not_switch_it_off() -> void:
	var asked_for: UserSettings = UserSettings.load_from()
	asked_for.crt_effect = true
	asked_for.save_to()

	var stage: Stage = _stage()
	stage.game().show_menu()

	assert_true(stage.crt_overlay().is_enabled(), "still on after a swap")


func test_the_settings_tick_box_turns_it_on_and_remembers() -> void:
	var rect: ColorRect = _something_to_draw_on()
	var overlay: CrtOverlay = _overlay_on(rect)
	var panel: SettingsPanel = PanelScene.instantiate()
	add_child_autofree(panel)

	var box: CheckBox = panel.get_node("%CrtCheck")
	box.button_pressed = true

	assert_true(overlay.is_enabled(), "on at once, not at the next launch")
	assert_true(UserSettings.load_from().crt_effect, "and written down")


func test_the_settings_tick_box_turns_it_off_again() -> void:
	var rect: ColorRect = _something_to_draw_on()
	var overlay: CrtOverlay = _overlay_on(rect)
	var panel: SettingsPanel = PanelScene.instantiate()
	add_child_autofree(panel)

	var box: CheckBox = panel.get_node("%CrtCheck")
	box.button_pressed = true
	box.button_pressed = false

	assert_false(overlay.is_enabled())
	assert_false(UserSettings.load_from().crt_effect)


## The panel is shown in two places and the other copy may have been used in
## between, so it reads the setting again every time it comes back on screen.
func test_the_tick_box_shows_the_saved_state_when_the_panel_reopens() -> void:
	var panel: SettingsPanel = PanelScene.instantiate()
	add_child_autofree(panel)
	var box: CheckBox = panel.get_node("%CrtCheck")

	var asked_for: UserSettings = UserSettings.load_from()
	asked_for.crt_effect = true
	asked_for.save_to()
	panel.refresh()

	assert_true(box.button_pressed)


# ------------------------------------------------------------ jiggle physics
# The gag setting (D433). The wobble itself is a shader and is not checked
# here; what is checked is that the material goes on for a wobble and comes
# off after it, that the filter is never touched, and that the row saves.


func _click() -> InputEventMouseButton:
	var press: InputEventMouseButton = InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	return press


func test_with_jiggle_off_a_click_changes_nothing() -> void:
	var rect: ColorRect = _something_to_draw_on()
	var overlay: CrtOverlay = _overlay_on(rect)

	overlay._input(_click())

	assert_null(rect.material, "no material: the picture exactly as it was")
	assert_eq(overlay.jiggle_energy(), 0.0)


func test_a_click_puts_the_jiggle_material_on_while_it_wobbles() -> void:
	var rect: ColorRect = _something_to_draw_on()
	var overlay: CrtOverlay = _overlay_on(rect)
	overlay.enable_jiggle(true, 50)

	overlay._input(_click())

	assert_eq(rect.material, CrtOverlay.JIGGLE_MATERIAL)
	assert_eq(rect.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST, "pixel art stays nearest")


func test_a_scroll_wobbles_too() -> void:
	var rect: ColorRect = _something_to_draw_on()
	var overlay: CrtOverlay = _overlay_on(rect)
	overlay.enable_jiggle(true, 50)
	var wheel: InputEventMouseButton = InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true

	overlay._input(wheel)

	assert_eq(overlay.jiggle_energy(), 1.0)


func test_a_key_does_not_wobble() -> void:
	var rect: ColorRect = _something_to_draw_on()
	var overlay: CrtOverlay = _overlay_on(rect)
	overlay.enable_jiggle(true, 50)
	var key: InputEventKey = InputEventKey.new()
	key.keycode = KEY_SPACE
	key.pressed = true

	overlay._input(key)

	assert_null(rect.material)


func test_the_wobble_dies_away_and_takes_its_material_with_it() -> void:
	# Between wobbles a player with the setting on pays nothing for it.
	var rect: ColorRect = _something_to_draw_on()
	var overlay: CrtOverlay = _overlay_on(rect)
	overlay.enable_jiggle(true, 50)
	overlay.kick_jiggle()

	overlay.advance_jiggle(CrtOverlay.JIGGLE_SECONDS * 0.5)
	assert_almost_eq(overlay.jiggle_energy(), 0.5, 0.001, "half way down")
	assert_eq(rect.material, CrtOverlay.JIGGLE_MATERIAL, "still wobbling")

	overlay.advance_jiggle(CrtOverlay.JIGGLE_SECONDS)
	assert_eq(overlay.jiggle_energy(), 0.0)
	assert_null(rect.material, "gone once it is still")


func test_with_the_crt_effect_on_the_wobble_rides_on_the_crt_material() -> void:
	var rect: ColorRect = _something_to_draw_on()
	var overlay: CrtOverlay = _overlay_on(rect)
	overlay.enable(true)
	overlay.enable_jiggle(true, 100)

	overlay.kick_jiggle()

	assert_eq(rect.material, CrtOverlay.MATERIAL, "one material slot, and CRT keeps it")
	assert_eq(rect.texture_filter, CanvasItem.TEXTURE_FILTER_LINEAR, "the CRT's own filter")
	assert_eq(CrtOverlay.MATERIAL.get_shader_parameter("jiggle_energy"), 1.0)
	assert_eq(CrtOverlay.MATERIAL.get_shader_parameter("jiggle_pixels"), CrtOverlay.JIGGLE_MOST_PIXELS)

	overlay.advance_jiggle(CrtOverlay.JIGGLE_SECONDS * 2.0)
	assert_eq(rect.material, CrtOverlay.MATERIAL, "and keeps it after the wobble")


func test_turning_it_off_mid_wobble_stops_it_at_once() -> void:
	var rect: ColorRect = _something_to_draw_on()
	var overlay: CrtOverlay = _overlay_on(rect)
	overlay.enable_jiggle(true, 50)
	overlay.kick_jiggle()

	overlay.enable_jiggle(false, 50)

	assert_eq(overlay.jiggle_energy(), 0.0)
	assert_null(rect.material)


func test_the_strength_sets_how_far_a_row_moves() -> void:
	var rect: ColorRect = _something_to_draw_on()
	var overlay: CrtOverlay = _overlay_on(rect)

	overlay.enable_jiggle(true, 50)

	assert_eq(
		CrtOverlay.JIGGLE_MATERIAL.get_shader_parameter("jiggle_pixels"),
		CrtOverlay.JIGGLE_MOST_PIXELS * 0.5,
	)


func test_the_game_switches_jiggle_to_whatever_was_saved() -> void:
	var asked_for: UserSettings = UserSettings.load_from()
	asked_for.jiggle_physics = true
	asked_for.save_to()

	assert_true(_stage().crt_overlay().is_jiggle_enabled())


func test_the_jiggle_box_turns_it_on_and_remembers() -> void:
	var rect: ColorRect = _something_to_draw_on()
	var overlay: CrtOverlay = _overlay_on(rect)
	var panel: SettingsPanel = PanelScene.instantiate()
	add_child_autofree(panel)

	var box: CheckBox = panel.get_node("%JiggleCheck")
	box.button_pressed = true

	assert_true(overlay.is_jiggle_enabled(), "on at once")
	assert_eq(overlay.jiggle_energy(), 1.0, "and shows itself with a wobble")
	assert_true(UserSettings.load_from().jiggle_physics, "and written down")


func test_the_strength_is_greyed_out_while_the_box_is_unticked() -> void:
	var panel: SettingsPanel = PanelScene.instantiate()
	add_child_autofree(panel)
	var box: CheckBox = panel.get_node("%JiggleCheck")
	var slider: HSlider = panel.get_node("%JiggleSlider")

	assert_false(slider.editable, "unticked: greyed out")
	box.button_pressed = true
	assert_true(slider.editable, "ticked: live")
	box.button_pressed = false
	assert_false(slider.editable, "unticked again")


func test_the_strength_slider_is_saved_and_applied() -> void:
	var rect: ColorRect = _something_to_draw_on()
	var overlay: CrtOverlay = _overlay_on(rect)
	var panel: SettingsPanel = PanelScene.instantiate()
	add_child_autofree(panel)
	(panel.get_node("%JiggleCheck") as CheckBox).button_pressed = true
	var slider: HSlider = panel.get_node("%JiggleSlider")

	slider.value = 80

	assert_eq(UserSettings.load_from().jiggle_amount, 80, "written down")
	assert_eq((panel.get_node("%JiggleValue") as Label).text, "80%")
	assert_eq(
		CrtOverlay.JIGGLE_MATERIAL.get_shader_parameter("jiggle_pixels"),
		CrtOverlay.JIGGLE_MOST_PIXELS * 0.8,
	)

# ------------------------------------------------- what squiggles (D434)

const PICTURE: Vector2 = Vector2(640, 360)


func _control_at(rect: Rect2, parent: Node = null) -> Control:
	var control: Control = Control.new()
	if parent == null:
		add_child_autofree(control)
	else:
		parent.add_child(control)
	control.position = rect.position
	control.size = rect.size
	return control


func test_a_clicked_button_is_what_squiggles() -> void:
	var button: Control = _control_at(Rect2(100, 50, 80, 16))

	assert_eq(CrtOverlay.element_rect(button, false, PICTURE), Rect2(100, 50, 80, 16))


func test_a_click_on_nothing_squiggles_nothing() -> void:
	assert_eq(CrtOverlay.element_rect(null, false, PICTURE), Rect2())


func test_a_click_on_a_whole_panel_squiggles_nothing() -> void:
	# That would be the whole-screen wobble again; only its neighbors move.
	var panel: Control = _control_at(Rect2(0, 0, 600, 300))

	assert_eq(CrtOverlay.element_rect(panel, false, PICTURE), Rect2())


func test_a_scroll_squiggles_the_list_being_scrolled() -> void:
	var list: ScrollContainer = ScrollContainer.new()
	add_child_autofree(list)
	list.position = Vector2(10, 20)
	list.size = Vector2(600, 300)
	var row: Control = _control_at(Rect2(0, 0, 300, 12), list)

	assert_eq(
		CrtOverlay.element_rect(row, true, PICTURE),
		Rect2(10, 20, 600, 300),
		"the whole list, however big",
	)
	assert_eq(
		CrtOverlay.element_rect(row, false, PICTURE),
		Rect2(10, 20, 300, 12),
		"a click is still the row",
	)


func test_the_element_and_its_neighbors_reach_the_shader() -> void:
	var rect: ColorRect = _something_to_draw_on()
	var overlay: CrtOverlay = _overlay_on(rect)
	overlay.enable_jiggle(true, 50)

	overlay.kick_jiggle(Rect2(100, 50, 80, 16), Vector2(140, 58), [Rect2(100, 70, 80, 16)])

	assert_eq(overlay.jiggle_rect(), Rect2(100, 50, 80, 16))
	assert_eq(CrtOverlay.JIGGLE_MATERIAL.get_shader_parameter("jiggle_rect"), Vector4(100, 50, 80, 16))
	var rects: PackedVector4Array = CrtOverlay.JIGGLE_MATERIAL.get_shader_parameter("jiggle_neighbor_rects")
	assert_eq(rects.size(), JiggleNeighbors.MOST, "padded to the shader's array")
	assert_eq(rects[0], Vector4(100, 70, 80, 16))
	assert_eq(rects[1], Vector4.ZERO, "a spare place is empty")
	assert_eq(CrtOverlay.JIGGLE_MATERIAL.get_shader_parameter("jiggle_age"), 0.0)

	overlay.advance_jiggle(CrtOverlay.JIGGLE_SECONDS * 0.5)
	assert_almost_eq(
		CrtOverlay.JIGGLE_MATERIAL.get_shader_parameter("jiggle_age") as float,
		CrtOverlay.JIGGLE_SECONDS * 0.5,
		0.001,
		"the neighbors' clock follows the wobble",
	)


func test_the_game_hands_the_overlay_its_viewport() -> void:
	var stage: Stage = _stage()

	assert_eq(stage.crt_overlay().game_viewport, stage.game_viewport())


func test_a_drag_does_not_hold_the_neighbors_still() -> void:
	# Dragging a slider starts the same wobble over and over. Each start used
	# as time zero would mean a neighbor that waits its turn never moves.
	var overlay: CrtOverlay = _overlay_on(_something_to_draw_on())
	overlay.enable_jiggle(true, 50)
	overlay.kick_jiggle(Rect2(100, 50, 80, 16))
	overlay.advance_jiggle(0.1)

	overlay.kick_jiggle(Rect2(100, 50, 80, 16))
	assert_almost_eq(CrtOverlay.JIGGLE_MATERIAL.get_shader_parameter("jiggle_age") as float, 0.1, 0.001)

	overlay.kick_jiggle(Rect2(300, 50, 80, 16))
	assert_eq(CrtOverlay.JIGGLE_MATERIAL.get_shader_parameter("jiggle_age"), 0.0, "another element starts afresh")


func test_the_click_itself_says_where_it_was() -> void:
	# Not the machine's real pointer, which is somewhere else for a click the
	# shot tools send.
	var rect: ColorRect = _something_to_draw_on()
	rect.position = Vector2(100, 40)
	var overlay: CrtOverlay = _overlay_on(rect)
	overlay.enlargement = 2
	var press: InputEventMouseButton = _click()
	press.position = Vector2(300, 100)

	overlay._input(press)

	assert_eq(overlay._pointer, Vector2(100, 30), "in picture pixels, past the black bars")


func test_every_effect_is_drawn_once_at_launch_so_their_first_use_does_not_freeze() -> void:
	var rect: ColorRect = _something_to_draw_on()
	var overlay: CrtOverlay = _overlay_on(rect)
	overlay.enable(false)

	overlay.warm_up()
	assert_eq(rect.material, CrtOverlay.MATERIAL, "the tube drawn, so it gets compiled")
	assert_false(overlay.is_enabled(), "without switching the setting on")

	overlay._on_warm_up_drawn()
	assert_eq(rect.material, CrtOverlay.JIGGLE_MATERIAL, "then the wobble")
	assert_eq(overlay.jiggle_energy(), 0.0, "and still")

	overlay._on_warm_up_drawn()
	assert_eq(rect.material, CrtOverlay.COLORBLIND_MATERIAL, "then the color swap")
	assert_false(overlay.is_colorblind_enabled(), "without switching the setting on")

	overlay._on_warm_up_drawn()
	assert_null(rect.material, "gone after one frame each")


func test_with_the_crt_effect_on_the_launch_draw_waits_until_it_is_off() -> void:
	var rect: ColorRect = _something_to_draw_on()
	var overlay: CrtOverlay = _overlay_on(rect)
	overlay.enable(true)

	overlay.warm_up()
	assert_eq(rect.material, CrtOverlay.MATERIAL, "the tube stays on")
	overlay._on_warm_up_drawn()
	assert_eq(rect.material, CrtOverlay.MATERIAL, "and after its first frame")

	overlay.enable(false)
	assert_eq(rect.material, CrtOverlay.JIGGLE_MATERIAL, "the wobble's turn now")
	overlay._on_warm_up_drawn()
	overlay._on_warm_up_drawn()
	assert_null(rect.material)


# ------------------------------------------------- colorblind mode (D456)
# The swap itself is a shader and is not checked here; which colors it is given
# is, in `test_colorblind_colors.gd`.


func _picture() -> ImageTexture:
	return ImageTexture.create_from_image(Image.create_empty(640, 360, false, Image.FORMAT_RGBA8))


func _overlay_reading(picture: Texture2D, target: CanvasItem) -> CrtOverlay:
	var overlay: CrtOverlay = _overlay_on(target)
	overlay.source = picture
	return overlay


func test_colorblind_mode_goes_straight_on_the_picture() -> void:
	var rect: ColorRect = _something_to_draw_on()
	var picture: ImageTexture = _picture()
	var overlay: CrtOverlay = _overlay_reading(picture, rect)

	overlay.enable_colorblind(true)
	assert_eq(rect.material, CrtOverlay.COLORBLIND_MATERIAL)
	assert_eq(rect.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST, "pixel art stays nearest")
	assert_eq(CrtOverlay.COLORBLIND_MATERIAL.get_shader_parameter("picture"), picture)

	overlay.enable_colorblind(false)
	assert_null(rect.material, "off: the picture exactly as it was")


func test_with_colorblind_mode_off_the_other_effects_read_the_game_itself() -> void:
	var picture: ImageTexture = _picture()
	var overlay: CrtOverlay = _overlay_reading(picture, _something_to_draw_on())

	overlay.enable(true)

	assert_eq(CrtOverlay.MATERIAL.get_shader_parameter("picture"), picture)
	assert_eq(CrtOverlay.JIGGLE_MATERIAL.get_shader_parameter("picture"), picture)
	assert_eq(overlay.find_children("*", "SubViewport", true, false).size(), 0, "nothing extra is drawn")


func test_the_crt_effect_and_the_wobble_read_the_swapped_picture() -> void:
	var rect: ColorRect = _something_to_draw_on()
	var picture: ImageTexture = _picture()
	var overlay: CrtOverlay = _overlay_reading(picture, rect)
	overlay.enable(true)

	overlay.enable_colorblind(true)
	assert_eq(rect.material, CrtOverlay.MATERIAL, "the tube keeps the material slot")
	assert_eq(rect.texture_filter, CanvasItem.TEXTURE_FILTER_LINEAR, "and its own filter")
	var swapped: SubViewport = overlay.find_children("*", "SubViewport", true, false)[0]
	assert_eq(swapped.size, Vector2i(640, 360), "the size of the game's picture")
	assert_eq(CrtOverlay.MATERIAL.get_shader_parameter("picture"), swapped.get_texture())
	assert_eq(CrtOverlay.JIGGLE_MATERIAL.get_shader_parameter("picture"), swapped.get_texture())

	overlay.enable_colorblind(false)
	assert_eq(CrtOverlay.MATERIAL.get_shader_parameter("picture"), picture, "the game itself again")
	assert_eq(swapped.render_target_update_mode, SubViewport.UPDATE_DISABLED, "and the copy is not drawn")


func test_a_wobble_hands_back_to_colorblind_mode() -> void:
	var rect: ColorRect = _something_to_draw_on()
	var overlay: CrtOverlay = _overlay_reading(_picture(), rect)
	overlay.enable_colorblind(true)
	overlay.enable_jiggle(true, 50)

	overlay.kick_jiggle()
	assert_eq(rect.material, CrtOverlay.JIGGLE_MATERIAL)

	overlay.advance_jiggle(CrtOverlay.JIGGLE_SECONDS * 2.0)
	assert_eq(rect.material, CrtOverlay.COLORBLIND_MATERIAL)


func test_the_game_switches_colorblind_mode_to_whatever_was_saved() -> void:
	assert_false(_stage().crt_overlay().is_colorblind_enabled())

	var asked_for: UserSettings = UserSettings.load_from()
	asked_for.colorblind_mode = true
	asked_for.save_to()

	assert_true(_stage().crt_overlay().is_colorblind_enabled())


func test_the_colorblind_box_works_at_once_and_remembers() -> void:
	var overlay: CrtOverlay = _overlay_on(_something_to_draw_on())
	var panel: SettingsPanel = PanelScene.instantiate()
	add_child_autofree(panel)
	var box: CheckBox = panel.get_node("%ColorblindCheck")
	assert_false(box.button_pressed)

	box.button_pressed = true
	assert_true(overlay.is_colorblind_enabled(), "on at once")
	assert_true(UserSettings.load_from().colorblind_mode, "and written down")

	box.button_pressed = false
	assert_false(overlay.is_colorblind_enabled())
	assert_false(UserSettings.load_from().colorblind_mode)


func test_the_colorblind_box_shows_the_saved_state_when_the_panel_reopens() -> void:
	var panel: SettingsPanel = PanelScene.instantiate()
	add_child_autofree(panel)
	var asked_for: UserSettings = UserSettings.load_from()
	asked_for.colorblind_mode = true
	asked_for.save_to()

	panel.refresh()

	assert_true((panel.get_node("%ColorblindCheck") as CheckBox).button_pressed)


# ------------------------------------------------- which neighbors (D435)

func _button_at(rect: Rect2, parent: Node) -> Button:
	var button: Button = Button.new()
	parent.add_child(button)
	button.position = rect.position
	button.size = rect.size
	return button


func _board() -> Control:
	return _control_at(Rect2(Vector2.ZERO, PICTURE))


func test_the_nearest_come_first_and_the_far_stay_still() -> void:
	var board: Control = _board()
	var clicked: Button = _button_at(Rect2(100, 100, 80, 40), board)
	var further: Button = _button_at(Rect2(100, 180, 80, 40), board)
	var nearer: Button = _button_at(Rect2(190, 100, 80, 40), board)
	_button_at(Rect2(500, 300, 80, 40), board)

	var found: Array[Rect2] = JiggleNeighbors.near(board, clicked, Vector2(140, 120))

	assert_eq(found, [nearer.get_global_rect(), further.get_global_rect()] as Array[Rect2])


func test_a_neighbor_is_weaker_and_later_the_further_it_is() -> void:
	var near_by: Vector2 = JiggleNeighbors.sway(Rect2(0, 10, 50, 10), Vector2.ZERO)
	var far_off: Vector2 = JiggleNeighbors.sway(Rect2(0, 60, 50, 10), Vector2.ZERO)

	assert_gt(near_by.x, far_off.x, "weaker")
	assert_lt(near_by.y, far_off.y, "later")
	assert_lt(near_by.x, 1.0, "never as hard as the clicked element")


func test_a_row_jiggles_whole_but_the_clicked_one_by_its_parts() -> void:
	var board: Control = _board()
	var rows: Array[PanelContainer] = []
	for index: int in 2:
		var row: PanelContainer = PanelContainer.new()
		board.add_child(row)
		row.position = Vector2(0, 100 + index * 20)
		row.size = Vector2(200, 18)
		rows.append(row)
	# A container has not laid its children out yet at this point, so the
	# clicked row is a plain control with its parts placed by hand.
	var parts: Control = _control_at(Rect2(0, 60, 200, 18), board)
	var label: Label = Label.new()
	label.text = "100"
	parts.add_child(label)
	label.position = Vector2(100, 0)
	label.size = Vector2(40, 16)
	var buy: Control = _control_at(Rect2(150, 0, 40, 18), parts)

	var found: Array[Rect2] = JiggleNeighbors.near(board, buy, Vector2(170, 69))

	assert_has(found, rows[0].get_global_rect(), "the next row, whole")
	assert_has(found, rows[1].get_global_rect())
	assert_has(found, label.get_global_rect(), "the clicked row's other part")
	assert_does_not_have(found, parts.get_global_rect(), "not the row around the click")
	assert_does_not_have(found, buy.get_global_rect(), "nor the clicked element again")


func test_what_is_hidden_or_behind_a_panel_stays_still() -> void:
	# The board behind the pause menu would otherwise jiggle through it.
	var board: Control = _board()
	_button_at(Rect2(100, 100, 80, 40), board)
	var menu: Control = _control_at(Rect2(Vector2.ZERO, PICTURE), board)
	var shown: Button = _button_at(Rect2(200, 100, 80, 40), menu)
	_button_at(Rect2(200, 150, 80, 40), menu).hide()

	assert_eq(JiggleNeighbors.near(board, null, Vector2(190, 120)), [shown.get_global_rect()] as Array[Rect2])


func test_a_row_scrolled_out_of_sight_stays_still() -> void:
	var board: Control = _board()
	var list: Control = _control_at(Rect2(0, 100, 200, 50), board)
	list.clip_contents = true
	_button_at(Rect2(0, 60, 200, 40), list)
	_button_at(Rect2(0, 30, 200, 40), list)

	var found: Array[Rect2] = JiggleNeighbors.near(board, null, Vector2(100, 140))

	assert_eq(found, [Rect2(0, 130, 200, 20)] as Array[Rect2], "only the part of a row that shows")
