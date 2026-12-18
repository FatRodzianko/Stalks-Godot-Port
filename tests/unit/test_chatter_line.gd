extends GutTest
## `ChatterLine`, one line of the DESK page's chatter (decisions.md D442): which
## words become links, and that it stands exactly as tall as the `TableText`
## label it replaced, so the page looks as it did.


const THEME_PATH: String = "res://assets/themes/stalks_theme.tres"
const WIDTH: int = 160


func _links(pairs: Dictionary) -> Dictionary[String, StringName]:
	var links: Dictionary[String, StringName] = {}
	for symbol: String in pairs:
		links[symbol] = pairs[symbol]
	return links


func test_each_ticker_becomes_a_link_to_its_stalk() -> void:
	var markup: String = ChatterLine.linked_words(
		"Sold SGNX, bought CHPZ", _links({"SGNX": &"signal", "CHPZ": &"chips"})
	)
	assert_eq(markup, "Sold [url=signal]SGNX[/url], bought [url=chips]CHPZ[/url]")


func test_a_ticker_inside_a_longer_word_is_not_a_link() -> void:
	var markup: String = ChatterLine.linked_words("Covered MONOX, MONO", _links({"MONO": &"mono"}))
	assert_eq(markup, "Covered MONOX, [url=mono]MONO[/url]")


func test_every_place_a_ticker_stands_is_a_link() -> void:
	var markup: String = ChatterLine.linked_words("Sold FARM, bought FARM", _links({"FARM": &"farm"}))
	assert_eq(markup, "Sold [url=farm]FARM[/url], bought [url=farm]FARM[/url]")


func test_the_longer_of_two_tickers_at_one_place_wins() -> void:
	var markup: String = ChatterLine.linked_words("Bought BB BOND", _links({"BB": &"short", "BB BOND": &"long"}))
	assert_eq(markup, "Bought [url=long]BB BOND[/url]")


func test_markup_in_the_words_is_shown_as_written() -> void:
	var markup: String = ChatterLine.linked_words("Held [b]", _links({}))
	assert_eq(markup, "Held [lb]b]")


func test_no_links_leaves_the_words_plain() -> void:
	assert_eq(ChatterLine.linked_words("Held", _links({"FARM": &"farm"})), "Held")


func test_a_click_asks_for_the_stalk() -> void:
	var line: ChatterLine = ChatterLine.new()
	add_child_autofree(line)
	line.show_line("Bought FARM", _links({"FARM": &"farm"}), WIDTH)
	watch_signals(line)
	line.click_link(&"farm")
	assert_signal_emitted_with_parameters(line, "company_requested", [&"farm"])
	assert_eq(line.words(), "Bought FARM")


## The 3 px a `RichTextLabel` adds under its last line is taken off, on one
## line and on a line that wraps (D442).
func test_it_stands_as_tall_as_a_table_text_label() -> void:
	var box: VBoxContainer = VBoxContainer.new()
	box.theme = load(THEME_PATH) as Theme
	add_child_autofree(box)
	var pairs: Array[Array] = []
	for words: String in ["Sold SGNX, bought CHPZ", "Covered BBBB, MONO, shorted FARM and then a good deal more"]:
		var label: Label = Label.new()
		label.theme_type_variation = &"TableText"
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.x = WIDTH
		label.text = words
		box.add_child(label)
		var line: ChatterLine = ChatterLine.new()
		box.add_child(line)
		line.show_line(words, _links({"MONO": &"mono"}), WIDTH)
		pairs.append([label, line])
	for _frame: int in 3:
		await wait_process_frames(1)
	for pair: Array in pairs:
		var label: Label = pair[0]
		var line: ChatterLine = pair[1]
		assert_eq(line.size.y, label.size.y, label.text)
	assert_gt((pairs[1][0] as Label).get_line_count(), 1, "the second one wraps")


## The last line of a list keeps the gap, so its underline stays clear of
## what comes after it, the panel's frame on the DESK page (D442).
func test_the_last_line_keeps_the_gap_under_it() -> void:
	var box: VBoxContainer = VBoxContainer.new()
	box.theme = load(THEME_PATH) as Theme
	add_child_autofree(box)
	var label: Label = Label.new()
	label.theme_type_variation = &"TableText"
	label.custom_minimum_size.x = WIDTH
	label.text = "Bought FARM"
	box.add_child(label)
	var line: ChatterLine = ChatterLine.new()
	box.add_child(line)
	line.show_line("Bought FARM", _links({"FARM": &"farm"}), WIDTH)
	line.keeps_bottom_gap = true
	for _frame: int in 3:
		await wait_process_frames(1)
	assert_eq(line.size.y, label.size.y + float(line.get_theme_constant(&"line_separation")))
	assert_gt(line.get_theme_constant(&"line_separation"), 0)
