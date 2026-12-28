extends GutTest
## The colors "Colorblind Mode" swaps (decisions.md D456).
##
## The swap is a shader and nothing is rendered here, so these check the lists
## it is given: that every red in the palette is on them, that a color swapped
## or left alone cannot be mistaken for another, and that they are the length
## the shader's arrays are. How the result looks is a manual step
## (docs/manual-testing.md A8q).


const SHADER_PATH: String = "res://src/ui/colorblind_screen.gdshader"
const PALETTE_PATH: String = "res://src/ui/palette.gd"
const SCENES: String = "res://src/ui"

## The shader's NEAR_ENOUGH, doubled: two colors closer than this in every
## channel could both match one pixel.
const TOO_CLOSE: float = 1.2 / 255.0


## Every color constant in `Palette`, by name.
func _palette() -> Dictionary[String, Color]:
	var colors: Dictionary[String, Color] = {}
	var constants: Dictionary = (load(PALETTE_PATH) as Script).get_script_constant_map()
	for key: String in constants:
		if constants[key] is Color:
			colors[key] = constants[key]
	return colors


## Red enough to be lost against the green: the oranges and yellows are not.
func _is_red(color: Color) -> bool:
	return color.s > 0.1 and (color.h < 22.0 / 360.0 or color.h > 340.0 / 360.0)


func _dimmed(color: Color, brightness: float) -> Color:
	return Color(color.r * brightness, color.g * brightness, color.b * brightness)


func _too_close(one: Color, other: Color) -> bool:
	return (
		absf(one.r - other.r) < TOO_CLOSE
		and absf(one.g - other.g) < TOO_CLOSE
		and absf(one.b - other.b) < TOO_CLOSE
	)


func test_every_red_in_the_palette_is_swapped() -> void:
	var reds: PackedColorArray = ColorblindColors.reds()
	var found: int = 0
	var palette: Dictionary[String, Color] = _palette()
	for key: String in palette:
		if _is_red(palette[key]):
			found += 1
			assert_true(reds.has(palette[key]), "Palette.%s needs a line in ColorblindColors" % key)

	assert_eq(found, reds.size(), "and nothing that is not a red is on the list")


func test_every_red_has_its_own_magenta() -> void:
	var magentas: PackedColorArray = ColorblindColors.magentas()

	assert_eq(magentas.size(), ColorblindColors.reds().size())
	for magenta: Color in magentas:
		assert_false(_is_red(magenta), "%s is still a red" % magenta.to_html(false))
		assert_eq(magentas.count(magenta), 1, "two reds must not become one color")


func test_no_other_palette_color_is_mistaken_for_a_red() -> void:
	var palette: Dictionary[String, Color] = _palette()
	for key: String in palette:
		if _is_red(palette[key]):
			continue
		for drawn: float in ColorblindColors.BRIGHTNESSES:
			for listed: float in ColorblindColors.BRIGHTNESSES:
				for red: Color in ColorblindColors.reds():
					assert_false(
						_too_close(_dimmed(palette[key], drawn), _dimmed(red, listed)),
						"Palette.%s at %s looks like a red at %s" % [key, drawn, listed],
					)


## A dialog that dims the game by another amount would leave its reds red.
func test_every_dimming_panel_has_its_brightness_listed() -> void:
	var pattern: RegEx = RegEx.create_from_string("color = Color\\(0, 0, 0, (0\\.[0-9]+)\\)")
	var found: int = 0
	for path: String in _scenes_under(SCENES):
		for hit: RegExMatch in pattern.search_all(FileAccess.get_file_as_string(path)):
			found += 1
			var brightness: float = 1.0 - hit.get_string(1).to_float()
			var listed: bool = false
			for known: float in ColorblindColors.BRIGHTNESSES:
				if is_equal_approx(known, brightness):
					listed = true
			assert_true(listed, "%s dims the game to %s, which is not listed" % [path, brightness])

	assert_gt(found, 0, "there are dimming panels to check")


func test_the_shader_has_room_for_exactly_these_lists() -> void:
	var code: String = FileAccess.get_file_as_string(SHADER_PATH)

	assert_string_contains(code, "const int COLORS = %d;" % ColorblindColors.reds().size())
	assert_string_contains(code, "const int LEVELS = %d;" % ColorblindColors.BRIGHTNESSES.size())


func test_the_lists_reach_the_material() -> void:
	# The material is shared, so an earlier test may already have filled it.
	CrtOverlay.COLORBLIND_MATERIAL.set_shader_parameter("reds", PackedVector3Array())
	var overlay: CrtOverlay = CrtOverlay.new()
	overlay.target = ColorRect.new()
	autofree(overlay.target)
	add_child_autofree(overlay)

	overlay.enable_colorblind(true)

	var reds: PackedVector3Array = CrtOverlay.COLORBLIND_MATERIAL.get_shader_parameter("reds")
	assert_eq(reds.size(), ColorblindColors.reds().size())
	assert_eq(reds[0], Vector3(Palette.BEAR.r, Palette.BEAR.g, Palette.BEAR.b))


func _scenes_under(folder: String) -> PackedStringArray:
	var paths: PackedStringArray = PackedStringArray()
	for name: String in DirAccess.get_files_at(folder):
		if name.ends_with(".tscn"):
			paths.append(folder.path_join(name))
	for name: String in DirAccess.get_directories_at(folder):
		paths.append_array(_scenes_under(folder.path_join(name)))
	return paths
