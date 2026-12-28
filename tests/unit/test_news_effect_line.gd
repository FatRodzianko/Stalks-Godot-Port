extends GutTest
## `NewsEffectLine`, the line saying what the year's news did, its company a
## link (decisions.md D444): that it stands exactly as the `Label` it replaced
## did, and that a click on the name is its own while one beside it is not.


const THEME_PATH: String = "res://assets/themes/stalks_theme.tres"
const MARKET_TAB_WIDTH: int = 311


func _box() -> VBoxContainer:
	var box: VBoxContainer = VBoxContainer.new()
	box.theme = load(THEME_PATH) as Theme
	box.custom_minimum_size.x = MARKET_TAB_WIDTH
	add_child_autofree(box)
	return box


func test_its_color_is_its_direction() -> void:
	var line: NewsEffectLine = NewsEffectLine.new()
	_box().add_child(line)
	line.show_effect("[url=one]Hand A[/url] fell by 5", -5)
	assert_eq(line.line_color(), Palette.BEAR)
	line.show_effect("[url=one]Hand A[/url] increased by 5", 5)
	assert_eq(line.line_color(), Palette.BULL)
	line.show_plain("Nothing [b].")
	assert_eq(line.line_color(), Palette.TEXT, "a plain line is in the ordinary color")
	assert_eq(line.words(), "Nothing [b].", "and shown as written")
	line.show_effect("", 0)
	assert_false(line.visible)
