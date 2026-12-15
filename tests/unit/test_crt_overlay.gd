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
	# That would be the whole-screen wobble again; the ripple plays instead.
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


func test_the_element_and_the_ripple_reach_the_shader() -> void:
	var rect: ColorRect = _something_to_draw_on()
	var overlay: CrtOverlay = _overlay_on(rect)
	overlay.enable_jiggle(true, 50)

	overlay.kick_jiggle(Rect2(100, 50, 80, 16), Vector2(140, 58))

	assert_eq(overlay.jiggle_rect(), Rect2(100, 50, 80, 16))
	assert_eq(CrtOverlay.JIGGLE_MATERIAL.get_shader_parameter("jiggle_rect"), Vector4(100, 50, 80, 16))
	assert_eq(CrtOverlay.JIGGLE_MATERIAL.get_shader_parameter("jiggle_origin"), Vector2(140, 58))
	assert_eq(CrtOverlay.JIGGLE_MATERIAL.get_shader_parameter("jiggle_age"), 0.0)

	overlay.advance_jiggle(CrtOverlay.JIGGLE_SECONDS * 0.5)
	assert_almost_eq(
		CrtOverlay.JIGGLE_MATERIAL.get_shader_parameter("jiggle_age") as float,
		CrtOverlay.JIGGLE_SECONDS * 0.5,
		0.001,
		"the ripple's age follows the wobble",
	)


func test_the_game_hands_the_overlay_its_viewport() -> void:
	var stage: Stage = _stage()

	assert_eq(stage.crt_overlay().game_viewport, stage.game_viewport())