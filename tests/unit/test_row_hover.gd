extends GutTest
## A clickable row lights under the mouse and keeps the plain cursor; the
## pointing hand is for links only (decisions.md D424).
##
## Covers the table kit's rows (`CellRow`) and the Exchange's rows
## (`CompanyRow`), and that each hover style has its rest style's padding, so
## lighting a row moves nothing. Not covered: a real mouse; that is
## docs/manual-testing.md section CS.

const CellRowScene: PackedScene = preload("res://src/ui/widgets/cell_row.tscn")
const CompanyRowScene: PackedScene = preload("res://src/ui/widgets/company_row.tscn")
const THEME: Theme = preload("res://assets/themes/stalks_theme.tres")

## Zero is the plain cursor.
const PLAIN: int = 0


func _line(position: int, selected: bool = false, clickable: bool = true) -> CellRow:
	var row: CellRow = CellRowScene.instantiate()
	add_child_autofree(row)
	row.configure([6, 6])
	row.show_as_line(position, selected)
	row.set_clickable(clickable)
	return row


func test_a_clickable_line_lights_under_the_mouse_and_goes_back() -> void:
	var row: CellRow = _line(0)
	row.mouse_entered.emit()
	assert_true(row.is_lit())
	assert_eq(row.theme_type_variation, &"TableLineHover")
	row.mouse_exited.emit()
	assert_false(row.is_lit())
	assert_eq(row.theme_type_variation, &"TableLine")


func test_a_striped_line_goes_back_to_its_stripe() -> void:
	var row: CellRow = _line(1)
	row.mouse_entered.emit()
	assert_eq(row.theme_type_variation, &"TableLineHover")
	row.mouse_exited.emit()
	assert_eq(row.theme_type_variation, &"TableLineStripe")


func test_a_selected_line_stays_as_it_is() -> void:
	var row: CellRow = _line(0, true)
	row.mouse_entered.emit()
	assert_false(row.is_lit())
	assert_eq(row.theme_type_variation, &"TableLineSelected")


func test_a_line_that_takes_no_click_does_not_light() -> void:
	var row: CellRow = _line(0, false, false)
	assert_false(row.mouse_entered.is_connected(row._on_row_mouse_entered) and row.is_lit())
	row._on_row_mouse_entered()
	assert_eq(row.theme_type_variation, &"TableLine")


## A table redraws its lines while the mouse is on one: the line must stay lit,
## and go back to what the redraw gave it.
func test_a_line_redrawn_under_the_mouse_stays_lit() -> void:
	var row: CellRow = _line(0)
	row.mouse_entered.emit()
	row.show_as_line(1)
	assert_eq(row.theme_type_variation, &"TableLineHover")
	row.show_as_line(0, true)
	assert_eq(row.theme_type_variation, &"TableLineSelected")
	row.show_as_line(1)
	row.mouse_exited.emit()
	assert_eq(row.theme_type_variation, &"TableLineStripe")


func test_a_clickable_plain_row_lights_too() -> void:
	var row: CellRow = CellRowScene.instantiate()
	add_child_autofree(row)
	row.configure([6])
	row.show_as_row()
	row.set_clickable(true)
	row.mouse_entered.emit()
	assert_eq(row.theme_type_variation, &"TableRowHover")
	row.mouse_exited.emit()
	assert_eq(row.theme_type_variation, &"TableRow")


func test_a_clickable_row_shows_the_plain_cursor() -> void:
	assert_eq(_line(0).mouse_default_cursor_shape, PLAIN)


func test_a_link_cell_still_shows_the_pointing_hand() -> void:
	var row: CellRow = _line(0, false, false)
	row.set_cell_link(0, true)
	var hands: int = 0
	for label: Node in row.find_children("*", "Label", true, false):
		if (label as Label).mouse_default_cursor_shape == Control.CURSOR_POINTING_HAND:
			hands += 1
	assert_eq(hands, 1)


func test_an_industry_line_lights_whole_and_shows_the_plain_cursor() -> void:
	var row: CompanyRow = CompanyRowScene.instantiate()
	add_child_autofree(row)
	row.configure_as_group(&"energy")
	assert_eq(row.mouse_default_cursor_shape, PLAIN)
	assert_eq(row.theme_type_variation, &"HeaderCard")
	row.mouse_entered.emit()
	assert_true(row.is_lit())
	assert_eq(row.theme_type_variation, &"HeaderCardHover")
	row.mouse_exited.emit()
	assert_eq(row.theme_type_variation, &"HeaderCard")


func test_the_exchanges_heading_line_does_not_light() -> void:
	var row: CompanyRow = CompanyRowScene.instantiate()
	add_child_autofree(row)
	row.configure_as_header()
	row.mouse_entered.emit()
	assert_false(row.is_lit())
	assert_eq(row.theme_type_variation, &"HeaderCard")


## Lighting a row must move nothing: each hover style has its rest style's
## padding on every side.
func test_each_hover_style_has_its_rest_styles_padding() -> void:
	var pairs: Dictionary[StringName, StringName] = {}
	pairs.merge(CellRow.HOVER_LOOKS)
	pairs.merge(CompanyRow.HOVER_LOOKS)
	pairs[&"PanelContainer"] = &"PanelHover"
	assert_eq(pairs.size(), 6)
	for rest: StringName in pairs:
		var rest_box: StyleBox = THEME.get_stylebox(&"panel", rest)
		var hover_box: StyleBox = THEME.get_stylebox(&"panel", pairs[rest])
		for side: Side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			assert_eq(hover_box.get_margin(side), rest_box.get_margin(side), "%s side %d" % [rest, side])


## The line in StalkleHeads' YOUR STALKS lights whole while the mouse is on its
## symbol, which a click opens the company from, and keeps the plain cursor
## (D425).
func test_a_side_panel_holding_lights_over_its_symbol() -> void:
	var row: SideHoldingRow = (load("res://src/ui/widgets/side_holding_row.tscn") as PackedScene).instantiate()
	add_child_autofree(row)
	var symbol: Label = row.get_node("%Name") as Label
	assert_eq(symbol.mouse_default_cursor_shape, PLAIN)
	symbol.mouse_entered.emit()
	assert_true(row.is_lit())
	symbol.mouse_exited.emit()
	assert_false(row.is_lit())
	assert_eq(row.theme_type_variation, &"Card")


## The base game's holdings row has the full name and never had the hand; it
## does not light.
func test_the_base_games_holding_row_does_not_light() -> void:
	var row: HoldingRow = (load("res://src/ui/widgets/holding_row.tscn") as PackedScene).instantiate()
	add_child_autofree(row)
	(row.get_node("%Name") as Label).mouse_entered.emit()
	assert_false(row.is_lit())


## Only links show the pointing hand (D424, D425): in `src/ui` it is set in
## the table kit's link cell and its clickable heading cell (which a sortable
## heading then clears).
func test_the_pointing_hand_is_set_nowhere_else() -> void:
	var found: PackedStringArray = []
	_find_hands("res://src/ui", found)
	found.sort()
	assert_eq(found, PackedStringArray([
		"res://src/ui/widgets/cell_row.gd",
	]))


func _find_hands(folder: String, found: PackedStringArray) -> void:
	for name: String in DirAccess.get_directories_at(folder):
		_find_hands(folder.path_join(name), found)
	for name: String in DirAccess.get_files_at(folder):
		if not (name.ends_with(".gd") or name.ends_with(".tscn")):
			continue
		var text: String = FileAccess.get_file_as_string(folder.path_join(name))
		if text.contains("CURSOR_POINTING_HAND") or text.contains("mouse_default_cursor_shape = 2"):
			found.append(folder.path_join(name))


## Every hover style is the band a selected line has (D427), so one color
## means "the mouse is here or this is chosen" across the game.
func test_every_hover_style_is_the_selected_lines_band() -> void:
	var band: Color = (THEME.get_stylebox(&"panel", &"TableLineSelected") as StyleBoxFlat).bg_color
	for style: StringName in [&"TableLineHover", &"TableRowHover", &"CardHover", &"HeaderCardHover", &"PanelHover"]:
		assert_eq((THEME.get_stylebox(&"panel", style) as StyleBoxFlat).bg_color, band, String(style))


## A track in the MUSIC tab's list lights under the mouse, as a table line
## does (D427). It draws its own line, so it says so itself.
func test_a_music_track_lights_under_the_mouse() -> void:
	var row: MusicTrackRow = (load("res://src/ui/widgets/music_track_row.tscn") as PackedScene).instantiate()
	add_child_autofree(row)
	assert_false(row.is_lit())
	row.mouse_entered.emit()
	assert_true(row.is_lit())
	row.mouse_exited.emit()
	assert_false(row.is_lit())
