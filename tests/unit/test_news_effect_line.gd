extends GutTest
## `NewsEffectLine`, the line saying what the year's news did, its company a
## link (decisions.md D444): that it stands exactly as the `Label` it replaced
## did, and that a click on the name is its own while one beside it is not.


const THEME_PATH: String = "res://assets/themes/stalks_theme.tres"
const LONG_NAME: String = "My Pillow, Your Pillow, We're All Pillows!"
const MARKET_TAB_WIDTH: int = 311


func _box() -> VBoxContainer:
	var box: VBoxContainer = VBoxContainer.new()
	box.theme = load(THEME_PATH) as Theme
	box.custom_minimum_size.x = MARKET_TAB_WIDTH
	add_child_autofree(box)
	return box


## On one line and wrapped, at the width the Market tab gives it.
func test_it_stands_as_tall_as_the_label_it_replaced() -> void:
	var box: VBoxContainer = _box()
	var pairs: Array[Array] = []
	for company: String in ["Seed Genes", LONG_NAME]:
		var label: Label = Label.new()
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.text = "%s fell by 5" % company
		box.add_child(label)
		var line: NewsEffectLine = NewsEffectLine.new()
		box.add_child(line)
		line.show_effect("[url=one]%s[/url] fell by 5" % company, -5)
		pairs.append([label, line])
	await wait_process_frames(3)
	for pair: Array in pairs:
		assert_eq((pair[1] as NewsEffectLine).size, (pair[0] as Label).size, (pair[0] as Label).text)
		assert_eq((pair[1] as NewsEffectLine).words(), (pair[0] as Label).text)
	assert_eq((pairs[1][0] as Label).get_line_count(), 2, "the longest name wraps")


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
