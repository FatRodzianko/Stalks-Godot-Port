extends GutTest
## The News Flow tab's screens (docs/news-flow-chart.md, Phases 2 and 3),
## driven through GUT's scene tree: given some news items, the right boxes and
## arrows are drawn, choosing a chain shows its members, clicking a box fills
## the details panel, and the Problems strip shows the validator's news errors.
## Phase 3: drawing and removing an arrow writes `requires`, a loop is refused,
## each kind is created with the right id in the right book, editing a field
## changes that field and nothing else, a chain can be renamed, and Save writes
## the changed books. Phase 4: a box's right-click menu, **Delete resource**
## (always asked) and **Remove from tree** (asked when it has arrows, and what
## Delete does), and undo and redo of every edit.
##
## The plugin that puts this screen in a tab at the top of the editor exists
## only inside the running editor, so it is tested by hand
## (manual-testing.md, sections Z and AA). Shipped books are loaded fresh, not
## as the shared cached copies, and every book, name file and retired list is
## kept under `user://`: nothing here writes a file under res://.


const CHART_SCENE: String = "res://addons/news_flow_chart/ui/news_chart.tscn"
## Inside this run's own folder (D318), so two runs side by side cannot
## empty each other's books.
var _scratch_dir: String = UserSettings.file_path.get_base_dir().path_join("news_flow_chart_ui_test")

var _checks_run: int = 0
## The stand-in report's runs and page openings, and what it reports.
var _reports_run: int = 0
var _pages_opened: int = 0
var _report_result: Dictionary = {}
## GUT's own window size, put back after a test that needed room for a
## dialog (`_room_for_a_dialog`); zero when nothing was changed.
var _window_size: Vector2i = Vector2i.ZERO


func before_each() -> void:
	DirAccess.make_dir_recursive_absolute(_scratch_dir)
	_checks_run = 0
	_reports_run = 0
	_pages_opened = 0
	_report_result = {&"ok": true, &"message": "Content coverage: 1 of 2 required slots written, 1 pending."}


func after_each() -> void:
	if _window_size != Vector2i.ZERO:
		get_tree().root.size = _window_size
		_window_size = Vector2i.ZERO
	for file_name: String in DirAccess.get_files_at(_scratch_dir):
		DirAccess.remove_absolute("%s/%s" % [_scratch_dir, file_name])


func _chart() -> NewsChart:
	var chart: NewsChart = (load(CHART_SCENE) as PackedScene).instantiate() as NewsChart
	chart.news_dir = _scratch_dir
	chart.chain_names_path = "%s/news_chains.cfg" % _scratch_dir
	chart.retired_ids_path = "%s/news_retired_ids.txt" % _scratch_dir
	chart.check_problems = _count_check
	chart.update_report = _count_report
	chart.open_report = _count_page_opened
	add_child_autofree(chart)
	return chart


## Stands in for the Problems check, which would otherwise run the real one.
func _count_check() -> Array[String]:
	_checks_run += 1
	return [] as Array[String]


## Stands in for Update report, which would otherwise start Godot and write
## the page.
func _count_report() -> Dictionary:
	_reports_run += 1
	return _report_result


## Stands in for opening the page in a browser.
func _count_page_opened() -> void:
	_pages_opened += 1


## Shows `lines`, all in one book, `market.tres` in the scratch folder.
func _show(
	chart: NewsChart,
	lines: Array[Resource],
	names: NewsChainNames = NewsChainNames.new(),
	problems: Array[String] = [],
) -> NewsBookEditor:
	var book: NewsBook = NewsBook.new()
	for line: Resource in lines:
		var list: Array = book.get(NewsKind.list_name(NewsKind.of(line)))
		list.append(line)
	var books: Dictionary[String, NewsBook] = {"%s/market.tres" % _scratch_dir: book}
	var editor: NewsBookEditor = NewsBookEditor.new(books)
	chart.show_content(editor, names, problems, NewsFieldChoices.library_from_files())
	return editor


## Books made here, laid out as the shipped ones are (market.tres,
## energy.tres, companies.tres, so each kind of new item has its book), with
## `mkt_bear_crash_1` and `_2` and `ind_energy_up_1` and `_2` already in them,
## so a new item's number is seen to follow the highest. The shipped books are
## not used: the owner keeps adding news to them with this tool (D320,
## docs/test-audit.md FH14).
func _show_scratch_books(chart: NewsChart) -> NewsBookEditor:
	var market: NewsBook = NewsBook.new()
	var market_news: Array[MarketNews] = []
	for id: String in ["mkt_bear_crash_1", "mkt_bear_crash_2"]:
		var line: MarketNews = MarketNews.new()
		line.id = StringName(id)
		line.mood = NewsBands.Mood.BEAR
		line.moves = NewsBands.bit(NewsBands.Move.CRASH)
		line.headline = "Words of %s" % id
		market_news.append(line)
	market.market_news = market_news
	var energy: NewsBook = NewsBook.new()
	var reports: Array[IndustryReport] = []
	for id: String in ["ind_energy_up_1", "ind_energy_up_2"]:
		var report: IndustryReport = _item(id)
		report.industry_id = &"energy"
		report.moves = NewsBands.bit(NewsBands.Move.UP)
		reports.append(report)
	energy.industry_reports = reports
	var books: Dictionary[String, NewsBook] = {
		"%s/market.tres" % _scratch_dir: market,
		"%s/energy.tres" % _scratch_dir: energy,
		"%s/companies.tres" % _scratch_dir: NewsBook.new(),
	}
	var editor: NewsBookEditor = NewsBookEditor.new(books)
	chart.show_content(editor, NewsChainNames.new(), [] as Array[String], NewsFieldChoices.library_from_files())
	return editor


## A general industry headline with this id, requiring `requires`.
func _item(id: String, requires: Array[StringName] = []) -> IndustryReport:
	var line: IndustryReport = IndustryReport.new()
	line.id = StringName(id)
	line.text = "Words of %s" % id
	line.requires = requires
	return line


## A leads to B and C, B leads to D and E; a second chain F to G; H on its own;
## and E also requires something that is not an item.
func _example() -> Array[Resource]:
	var lines: Array[Resource] = [
		_item("a"),
		_item("b", [&"a"]),
		_item("c", [&"a"]),
		_item("d", [&"b"]),
		_item("e", [&"b", &"no_such_item"]),
		_item("f"),
		_item("g", [&"f"]),
		_item("h"),
	]
	return lines


func _no_problems() -> Array[String]:
	return [] as Array[String]


func _box_ids(chart: NewsChart) -> PackedStringArray:
	var ids: PackedStringArray = []
	for box: NewsItemBox in chart.boxes():
		ids.append(String(box.item_id))
	ids.sort()
	return ids


func _shipped_lines() -> Array[Resource]:
	var books: Array[NewsBook] = []
	for file_name: String in DirAccess.get_files_at(ContentLibrary.NEWS_DIR):
		if file_name.ends_with(".tres"):
			var path: String = "%s/%s" % [ContentLibrary.NEWS_DIR, file_name]
			books.append(ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as NewsBook)
	return NewsContent.build(books, []).all_lines()


# ------------------------------------------------------------ chains and boxes


func test_each_chain_is_listed_by_its_root_and_the_first_is_shown() -> void:
	var chart: NewsChart = _chart()
	_show(chart, _example())
	assert_eq(chart.chain_labels(), PackedStringArray(["a", "f"]), "an item on its own is not a chain")
	assert_eq(_box_ids(chart), PackedStringArray(["a", "b", "c", "d", "e"]))


func test_one_arrow_for_each_requires_inside_the_chain() -> void:
	var chart: NewsChart = _chart()
	_show(chart, _example())
	var expected: Array[PackedStringArray] = [
		PackedStringArray(["a", "b"]),
		PackedStringArray(["a", "c"]),
		PackedStringArray(["b", "d"]),
		PackedStringArray(["b", "e"]),
	]
	assert_eq(chart.arrows(), expected, "the id that is not an item draws nothing")


func test_choosing_a_chain_in_the_list_shows_its_members() -> void:
	var chart: NewsChart = _chart()
	_show(chart, _example())
	var chain_list: ItemList = chart.get_node("%ChainList")
	chain_list.item_selected.emit(1)
	assert_eq(_box_ids(chart), PackedStringArray(["f", "g"]))
	assert_eq(chart.arrows(), [PackedStringArray(["f", "g"])] as Array[PackedStringArray])


func test_a_named_chain_shows_its_name_and_a_lost_name_is_a_problem() -> void:
	var names: NewsChainNames = NewsChainNames.new()
	names.names[&"a"] = "Oil crisis"
	names.names[&"h"] = "Lonely"
	var chart: NewsChart = _chart()
	_show(chart, _example(), names)
	assert_eq(chart.chain_labels(), PackedStringArray(["Oil crisis", "f"]))
	assert_string_contains(chart.problems_text(), "\"Lonely\"")


## A left click on the news item list at item `index`: the press, then the
## release, as the list receives them.
func _click_list(item_list: ItemList, index: int, release: bool = true) -> void:
	var at: Vector2 = item_list.get_item_rect(index).get_center()
	var press: InputEventMouseButton = InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = at
	item_list.gui_input.emit(press)
	if not release:
		return
	var let_go: InputEventMouseButton = press.duplicate()
	let_go.pressed = false
	item_list.gui_input.emit(let_go)


func test_clicking_an_item_in_the_list_shows_its_chain_and_selects_its_box() -> void:
	var chart: NewsChart = _chart()
	chart.set_anchors_preset(Control.PRESET_TOP_LEFT)
	chart.size = Vector2(1200, 800)
	_show(chart, _example())
	await wait_process_frames(2)
	var item_list: ItemList = chart.get_node("%NewsItemList")
	_click_list(item_list, Array(chart.news_item_labels()).find("g"))
	assert_eq(_box_ids(chart), PackedStringArray(["f", "g"]))
	assert_true(chart.box_for(&"g").selected)
	item_list.item_activated.emit(Array(chart.news_item_labels()).find("h"))
	assert_eq(_box_ids(chart), PackedStringArray(["h"]), "an item with no arrows is shown on its own; Enter too")


func test_pressing_on_the_list_changes_nothing_until_the_button_is_let_go() -> void:
	# Found by hand: opening the item on the press swapped the chart out from
	# under a drag that was just starting, so nothing could be dropped onto it.
	var chart: NewsChart = _chart()
	chart.set_anchors_preset(Control.PRESET_TOP_LEFT)
	chart.size = Vector2(1200, 800)
	_show(chart, _example())
	await wait_process_frames(2)
	var item_list: ItemList = chart.get_node("%NewsItemList")
	_click_list(item_list, Array(chart.news_item_labels()).find("h"), false)
	assert_eq(_box_ids(chart), PackedStringArray(["a", "b", "c", "d", "e"]), "the chain shown stays")


func test_a_box_shows_kind_id_conditions_and_the_first_words() -> void:
	var market: MarketNews = MarketNews.new()
	market.id = &"mkt_bear_crash_9"
	market.mood = NewsBands.Mood.BEAR
	market.moves = NewsBands.bit(NewsBands.Move.CRASH)
	market.headline = "one two three four five six seven eight nine ten"
	market.target_company = &"stryker"
	market.amount = -5
	var industry: IndustryReport = _item("ind_any_down_9")
	industry.moves = NewsBands.bit(NewsBands.Move.DOWN)
	var chart: NewsChart = _chart()
	_show(chart, [market, industry] as Array[Resource])

	chart.choose_item(&"mkt_bear_crash_9")
	var box: NewsItemBox = chart.box_for(&"mkt_bear_crash_9")
	assert_eq(box.title, "Market news")
	assert_eq(box.id_text(), "mkt_bear_crash_9")
	assert_eq(box.conditions_text(), "Mood: Bear  ·  Move: Crash  ·  Target: stryker  ·  Amount: -5")
	assert_eq(box.words_text(), "one two three four five six seven eight …", "the headline's own words, cut short")

	chart.choose_item(&"ind_any_down_9")
	box = chart.box_for(&"ind_any_down_9")
	assert_eq(box.title, "Industry headline")
	assert_eq(box.conditions_text(), "Industry: (any)  ·  Mood: Any  ·  Move: Down")
	assert_eq(box.words_text(), "Words of ind_any_down_9", "no headline, so the text")


## Every shipped item is listed, and the chain list holds exactly the chains
## the shipped items declare with `requires` and `requires_same_year`, worked
## out here from the files rather than written down. It once asserted there
## were none, which stopped being true with the first chain the owner wrote
## (`mkt_bear_crash_2` requiring `mkt_bear_down_2`, 2026-12-02).
func test_every_shipped_news_item_is_listed_with_the_chains_it_declares() -> void:
	var lines: Array[Resource] = _shipped_lines()
	var chart: NewsChart = _chart()
	_show(chart, lines)
	assert_eq(chart.news_item_labels().size(), lines.size())

	var groups: Array[Array] = _declared_chains(lines)
	assert_eq(chart.chain_labels().size(), groups.size(), "one entry per declared chain")
	if groups.is_empty():
		assert_eq(chart.boxes().size(), 0, "no chain, nothing drawn")
		return
	# The first chain is opened: its boxes are one declared chain, whole.
	var drawn: PackedStringArray = _box_ids(chart)
	var matched: bool = false
	for group: Array in groups:
		var ids: PackedStringArray = []
		for id: StringName in group:
			ids.append(String(id))
		ids.sort()
		matched = matched or ids == drawn
	assert_true(matched, "the boxes drawn are one declared chain: %s" % [drawn])


## The groups of shipped items joined by `requires` or `requires_same_year`,
## either way round: what the chart calls chains. Items with no link are left
## out, as the chart leaves them out.
static func _declared_chains(lines: Array[Resource]) -> Array[Array]:
	var links: Dictionary[StringName, Array] = {}
	for line: Resource in lines:
		var id: StringName = line.get("id")
		for field: String in ["requires", "requires_same_year"]:
			var needed: Variant = line.get(field)
			if needed == null:
				continue
			for other: StringName in needed:
				if not links.has(id):
					links[id] = []
				if not links.has(other):
					links[other] = []
				links[id].append(other)
				links[other].append(id)
	var seen: Dictionary[StringName, bool] = {}
	var groups: Array[Array] = []
	for start: StringName in links.keys():
		if seen.has(start):
			continue
		var group: Array[StringName] = []
		var waiting: Array[StringName] = [start]
		seen[start] = true
		while not waiting.is_empty():
			var at: StringName = waiting.pop_back()
			group.append(at)
			for next: StringName in links[at]:
				if not seen.has(next):
					seen[next] = true
					waiting.append(next)
		groups.append(group)
	return groups


func test_the_search_box_narrows_the_list_by_id_or_words() -> void:
	var chart: NewsChart = _chart()
	_show(chart, _example())
	chart.search("Words of G")
	assert_eq(chart.news_item_labels(), PackedStringArray(["g"]))
	chart.search("")
	assert_eq(chart.news_item_labels().size(), 8)


func test_arrange_lays_each_follower_out_below_what_it_requires() -> void:
	var chart: NewsChart = _chart()
	_show(chart, _example())
	await wait_process_frames(2)
	chart.arrange()
	for arrow: PackedStringArray in chart.arrows():
		var above: NewsItemBox = chart.box_for(StringName(arrow[0]))
		var below: NewsItemBox = chart.box_for(StringName(arrow[1]))
		assert_gt(below.position_offset.y, above.position_offset.y + above.size.y, "%s is below %s" % [arrow[1], arrow[0]])


# ------------------------------------------------------------------ details


func test_clicking_a_box_shows_every_field_in_the_details_panel() -> void:
	var whisper: Whisper = Whisper.new()
	whisper.id = &"whisp_company_worse_9"
	whisper.about = NewsBands.Subject.COMPANY
	whisper.subject = &"stryker"
	whisper.outcomes = NewsBands.bit(NewsBands.Outlook.FALLS)
	whisper.text = "Some words"
	whisper.requires = [&"a"]
	var lines: Array[Resource] = [_item("a"), whisper]
	var chart: NewsChart = _chart()
	_show(chart, lines)
	var details: NewsDetailsPanel = chart.get_node("%DetailsPanel")
	assert_eq(details.shown_fields(), {} as Dictionary[String, String], "nothing until a box is clicked")

	chart.box_for(&"whisp_company_worse_9").selected = true
	assert_eq(details.title_text(), "Whisper")
	var expected: Dictionary[String, String] = {
		"Id": "whisp_company_worse_9",
		"About": "Company",
		"Subject": "strYker!!! (stryker)",
		"Outcomes": "Falls",
		"Text": "Some words",
		"Requires": "a",
		"Plays Once": "No",
		"Move Conditions": "(empty)",
	}
	assert_eq(details.shown_fields(), expected)


# ----------------------------------------------------------------- problems


func test_the_problems_strip_shows_what_it_is_given_or_none() -> void:
	var chart: NewsChart = _chart()
	_show(chart, _example())
	assert_eq(chart.problems_text(), "Problems: none")
	var problems: Array[String] = ["News e requires no_such_item, which is not a news line."]
	_show(chart, _example(), NewsChainNames.new(), problems)
	assert_eq(chart.problems_text(), "Problems (1):\n%s" % problems[0])


func test_only_the_validators_news_errors_are_problems() -> void:
	var errors: Array[String] = [
		"News e requires no_such_item, which is not a news line.",
		"Duplicate news id: a",
		"res://src/data/news/x.tres is not a NewsBook",
		"Stalk spud has a bear_change out of range.",
	]
	assert_eq(NewsProblems.of(errors), errors.slice(0, 3))


func test_the_problems_file_reads_back_what_was_written() -> void:
	var path: String = _scratch_dir.path_join("problems.json")
	var problems: Array[String] = ["one", "two"]
	assert_eq(NewsProblems.write_result(problems, path), OK)
	assert_eq(NewsProblems.read_result(path), problems)
	DirAccess.remove_absolute(path)


func test_the_check_runs_the_real_validator_in_its_own_process() -> void:
	# The check the tab runs: a headless Godot process on the books as saved.
	# The shipped news is valid, so it finds nothing - and "did not run" would
	# show up here as a problem. So a red here may be the content, not the
	# tool: a shipped book that fails the validator fails this test too.
	assert_eq(NewsProblems.run_check(), [] as Array[String])


func test_a_box_is_no_taller_than_its_contents() -> void:
	# Found by hand on 2026-11-27: a Whisper box with three short lines stood
	# about 1,800 pixels tall, empty below its words.
	var chart: NewsChart = _chart()
	_show(chart, _example())
	await wait_process_frames(2)
	for box: NewsItemBox in chart.boxes():
		assert_almost_eq(box.size.y, box.get_combined_minimum_size().y, 1.0, String(box.item_id))


func test_godots_own_arrange_button_is_hidden() -> void:
	# It arranges only the selected boxes, so with one selected it does
	# nothing visible. The tab's Arrange button arranges them all.
	var chart: NewsChart = _chart()
	var canvas: GraphEdit = chart.get_node("%Chart")
	assert_false(canvas.show_arrange_button)


func test_arrange_moves_every_box_even_with_one_selected() -> void:
	var chart: NewsChart = _chart()
	_show(chart, _example())
	await wait_process_frames(2)
	var moved: NewsItemBox = chart.box_for(&"d")
	moved.position_offset = Vector2(-2000, -2000)
	moved.selected = true
	chart.arrange()
	assert_gt(moved.position_offset.y, chart.box_for(&"b").position_offset.y, "d is back below b")
	assert_true(moved.selected, "and still selected")


func test_an_arrow_runs_from_the_bottom_of_one_box_to_the_top_of_the_next_head_down() -> void:
	var chart: NewsChart = _chart()
	_show(chart, _example())
	await wait_process_frames(2)
	var canvas: NewsChartCanvas = chart.get_node("%Chart")
	var a: NewsItemBox = chart.box_for(&"a")
	var b: NewsItemBox = chart.box_for(&"b")
	var from_port: Vector2 = (a.position_offset + a.get_output_port_position(0)) * canvas.zoom
	var to_port: Vector2 = (b.position_offset + b.get_input_port_position(0)) * canvas.zoom
	var points: PackedVector2Array = canvas._get_connection_line(from_port, to_port)
	var bottom_of_a: Vector2 = (a.position_offset + Vector2(a.size.x / 2.0, a.size.y)) * canvas.zoom
	var top_of_b: Vector2 = (b.position_offset + Vector2(b.size.x / 2.0, 0.0)) * canvas.zoom
	var size: int = points.size()
	assert_eq(points[0], bottom_of_a, "leaves the bottom middle of the required box")
	assert_eq(points[size - 2], top_of_b, "the head's point is on the top middle of the box that requires")
	assert_lt(points[size - 3].y, top_of_b.y, "both barbs above the point: it points down")
	assert_lt(points[size - 1].y, top_of_b.y)


func test_a_line_being_dragged_still_has_a_head() -> void:
	var canvas: NewsChartCanvas = NewsChartCanvas.new()
	add_child_autofree(canvas)
	var from_position: Vector2 = Vector2(0, 0)
	var to_position: Vector2 = Vector2(200, 50)
	var points: PackedVector2Array = canvas._get_connection_line(from_position, to_position)
	assert_eq(points[0], from_position, "starts at the required item")
	var size: int = points.size()
	assert_eq(points[size - 2], to_position, "the head's point is on the item that requires")
	assert_eq(points[size - 4], to_position, "the line itself ends there too")
	assert_lt(points[size - 3].x, to_position.x, "one barb behind the point")
	assert_lt(points[size - 1].x, to_position.x, "and the other")
	assert_ne(points[size - 3].y, points[size - 1].y, "on either side of the line")


# ------------------------------------------------------- Phase 3: arrows


func _requires(editor: NewsBookEditor, id: StringName) -> Array[StringName]:
	return editor.find(id).get("requires")


func test_drawing_an_arrow_adds_the_id_to_requires() -> void:
	var chart: NewsChart = _chart()
	var editor: NewsBookEditor = _show(chart, _example())
	var canvas: GraphEdit = chart.get_node("%Chart")
	canvas.connection_request.emit(&"c", 0, &"d", 0)
	assert_eq(_requires(editor, &"d"), [&"b", &"c"] as Array[StringName])
	assert_has(chart.arrows(), PackedStringArray(["c", "d"]), "and the arrow is drawn")
	assert_string_contains(chart.status_text(), "Unsaved: market.tres")


func test_removing_an_arrow_removes_only_that_id() -> void:
	var chart: NewsChart = _chart()
	var editor: NewsBookEditor = _show(chart, _example())
	var canvas: NewsChartCanvas = chart.get_node("%Chart")
	canvas.arrow_delete_requested.emit(&"b", &"e")
	assert_eq(_requires(editor, &"e"), [&"no_such_item"] as Array[StringName], "every other requirement stays")
	assert_eq(_requires(editor, &"d"), [&"b"] as Array[StringName], "every other arrow stays")
	assert_does_not_have(chart.arrows(), PackedStringArray(["b", "e"]))


func test_an_arrow_that_would_make_a_loop_is_refused_and_says_why() -> void:
	var chart: NewsChart = _chart()
	var editor: NewsBookEditor = _show(chart, _example())
	var canvas: GraphEdit = chart.get_node("%Chart")
	canvas.connection_request.emit(&"d", 0, &"a", 0)
	assert_eq(_requires(editor, &"a"), [] as Array[StringName], "a still requires nothing")
	assert_string_contains(chart.status_text(), "loop")
	assert_false(chart.has_unsaved_changes())


func test_the_details_panel_adds_and_removes_a_requirement() -> void:
	var chart: NewsChart = _chart()
	var editor: NewsBookEditor = _show(chart, _example())
	chart.box_for(&"c").selected = true
	var details: NewsDetailsPanel = chart.get_node("%DetailsPanel")
	details.requirement_added.emit(&"h")
	assert_eq(_requires(editor, &"c"), [&"a", &"h"] as Array[StringName])
	details.requirement_removed.emit(&"a")
	assert_eq(_requires(editor, &"c"), [&"h"] as Array[StringName])


func test_an_item_dropped_on_the_chart_gets_a_box_where_it_was_dropped() -> void:
	var chart: NewsChart = _chart()
	_show(chart, _example())
	chart.add_to_chart(&"h", Vector2(500, 300))
	assert_eq(_box_ids(chart), PackedStringArray(["a", "b", "c", "d", "e", "h"]), "beside the chain already shown")
	assert_eq(chart.box_for(&"h").position_offset, Vector2(500, 300))


# ------------------------------------------------------- Phase 3: creating


func test_each_kind_is_created_with_its_id_in_its_book() -> void:
	var chart: NewsChart = _chart()
	var editor: NewsBookEditor = _show_scratch_books(chart)
	var count_before: int = chart.news_item_labels().size()
	var cases: Array[Dictionary] = [
		{
			"kind": NewsKind.Value.MARKET,
			"fields": {&"mood": NewsBands.Mood.BEAR, &"moves": NewsBands.bit(NewsBands.Move.CRASH)},
			"id": &"mkt_bear_crash_3",
			"book": "market.tres",
		},
		{
			"kind": NewsKind.Value.INDUSTRY,
			"fields": {&"industry_id": &"energy", &"moves": NewsBands.bit(NewsBands.Move.UP)},
			"id": &"ind_energy_up_3",
			"book": "energy.tres",
		},
		{
			"kind": NewsKind.Value.COMPANY,
			"fields": {&"company_id": &"stryker", &"moves": NewsBands.bit(NewsBands.Move.SURGE)},
			"id": &"cnews_stryker_surge_1",
			"book": "companies.tres",
		},
		{
			"kind": NewsKind.Value.WHISPER,
			"fields": {&"about": NewsBands.Subject.COMPANY, &"outcomes": NewsBands.bit(NewsBands.Outlook.FALLS)},
			"id": &"whisp_company_falls_1",
			"book": "market.tres",
		},
		{
			"kind": NewsKind.Value.CHATTER,
			"fields": {&"strategy": NpcStrategy.Value.VALUE, &"situation": NpcTraderDefinition.Situation.BOUGHT},
			"id": &"chat_value_bought_1",
			"book": "market.tres",
		},
	]
	var details: NewsDetailsPanel = chart.get_node("%DetailsPanel")
	for case: Dictionary in cases:
		chart.start_new_item(case["kind"])
		assert_true(details.is_draft_shown(), "Create and Cancel shown for a new item")
		var fields: Dictionary = case["fields"]
		for field: StringName in fields:
			details.field_changed.emit(field, fields[field])
		details.field_changed.emit(&"text", "Written by the test")
		details.create_pressed.emit()
		var id: StringName = case["id"]
		assert_eq(editor.book_path_of(id), "%s/%s" % [_scratch_dir, case["book"]], String(id))
		assert_not_null(chart.box_for(id), "%s has a box" % id)
		assert_eq(editor.find(id).get("text"), "Written by the test")
	assert_eq(chart.news_item_labels().size(), count_before + cases.size())


func test_cancel_makes_nothing() -> void:
	var chart: NewsChart = _chart()
	var editor: NewsBookEditor = _show(chart, _example())
	chart.start_new_item(NewsKind.Value.MARKET)
	var details: NewsDetailsPanel = chart.get_node("%DetailsPanel")
	details.cancel_pressed.emit()
	assert_false(details.is_draft_shown())
	assert_eq(editor.content().size(), 8)
	assert_false(chart.has_unsaved_changes())


# ------------------------------------------------------- Phase 3: editing


func _one_market_item(chart: NewsChart) -> NewsBookEditor:
	var market: MarketNews = MarketNews.new()
	market.id = &"mkt_bear_crash_9"
	market.mood = NewsBands.Mood.BEAR
	market.moves = NewsBands.bit(NewsBands.Move.CRASH)
	market.headline = "Some words"
	market.requires = [&"a"]
	var lines: Array[Resource] = [_item("a"), market]
	var editor: NewsBookEditor = _show(chart, lines)
	chart.choose_item(&"mkt_bear_crash_9")
	return editor


func test_the_id_is_shown_and_every_other_field_has_a_control_to_edit_it() -> void:
	var chart: NewsChart = _chart()
	_one_market_item(chart)
	var details: NewsDetailsPanel = chart.get_node("%DetailsPanel")
	assert_true(details.control_for(&"id") is Label, "an id is fixed once made")
	assert_true(details.control_for(&"mood") is OptionButton)
	assert_true(details.control_for(&"headline") is TextEdit)
	assert_true(details.control_for(&"target_company") is OptionButton, "a dropdown of companies")
	assert_true(details.control_for(&"amount") is SpinBox)


func test_the_company_dropdown_lists_every_company_and_none() -> void:
	var chart: NewsChart = _chart()
	_one_market_item(chart)
	var details: NewsDetailsPanel = chart.get_node("%DetailsPanel")
	var option: OptionButton = details.control_for(&"target_company")
	var library: ContentLibrary = NewsFieldChoices.library_from_files()
	assert_eq(option.item_count, library.companies.size() + 1)
	assert_eq(option.get_item_text(0), "(none)")


func test_changing_a_field_in_the_panel_changes_that_field_and_nothing_else() -> void:
	var chart: NewsChart = _chart()
	var editor: NewsBookEditor = _one_market_item(chart)
	var before: Dictionary[String, String] = {}
	for field: PackedStringArray in NewsItemSummary.fields(editor.find(&"mkt_bear_crash_9")):
		before[field[0]] = field[1]

	var details: NewsDetailsPanel = chart.get_node("%DetailsPanel")
	var mood: OptionButton = details.control_for(&"mood")
	mood.select(1)
	mood.item_selected.emit(1)
	var headline: TextEdit = details.control_for(&"headline")
	headline.text = "Other words"
	headline.text_changed.emit()

	var after: Dictionary[String, String] = {}
	for field: PackedStringArray in NewsItemSummary.fields(editor.find(&"mkt_bear_crash_9")):
		after[field[0]] = field[1]
	assert_eq(after["Mood"], "Bull")
	assert_eq(after["Headline"], "Other words")
	assert_eq(after["Id"], "mkt_bear_crash_9", "the id does not follow the mood")
	for name: String in before:
		if name != "Mood" and name != "Headline":
			assert_eq(after[name], before[name], name)
	assert_eq(chart.box_for(&"mkt_bear_crash_9").words_text(), "Other words", "the box follows the typing")


func test_plays_once_is_a_checkbox_that_sets_the_field() -> void:
	# D347: a yes-or-no field gets one checkbox.
	var chart: NewsChart = _chart()
	var editor: NewsBookEditor = _one_market_item(chart)
	var details: NewsDetailsPanel = chart.get_node("%DetailsPanel")
	var check: CheckBox = details.control_for(&"plays_once")
	assert_not_null(check, "Plays once has a checkbox")
	assert_false(check.button_pressed)
	assert_eq(details.shown_fields()["Plays Once"], "No")
	check.button_pressed = true
	assert_true(editor.find(&"mkt_bear_crash_9").get("plays_once"), "ticking it sets the field")
	assert_eq(NewsItemSummary.value_text(editor.find(&"mkt_bear_crash_9"), &"plays_once"), "Yes")
	assert_true(chart.undo())
	assert_false(editor.find(&"mkt_bear_crash_9").get("plays_once"), "undone")
	assert_false((details.control_for(&"plays_once") as CheckBox).button_pressed, "the panel shows it")


# ------------------------------------------------------- Phase 3: names and saving


func test_renaming_a_chain_names_it_in_the_list() -> void:
	var chart: NewsChart = _chart()
	_show(chart, _example())
	chart.choose_chain(1)
	chart.rename_chain("Oil crisis")
	assert_eq(chart.chain_labels(), PackedStringArray(["a", "Oil crisis"]))
	assert_true(chart.has_unsaved_changes())
	chart.rename_chain("")
	assert_eq(chart.chain_labels(), PackedStringArray(["a", "f"]), "an empty name gives back the root's id")


func test_a_name_follows_its_chain_when_an_item_is_put_in_front() -> void:
	var names: NewsChainNames = NewsChainNames.new()
	names.names[&"f"] = "Oil crisis"
	var chart: NewsChart = _chart()
	_show(chart, _example(), names)
	chart.link(&"h", &"f")
	assert_has(Array(chart.chain_labels()), "Oil crisis")
	assert_eq(names.names.keys(), [&"h"], "now kept under the new root")


func test_save_writes_the_changed_books_and_names_then_checks_again() -> void:
	var chart: NewsChart = _chart()
	_show(chart, _example())
	chart.link(&"c", &"d")
	chart.choose_chain(0)
	chart.rename_chain("Oil crisis")
	var checks_before: int = _checks_run
	assert_eq(chart.save(), [] as Array[String])
	assert_false(chart.has_unsaved_changes())
	assert_eq(_checks_run, checks_before + 1, "Problems is refreshed after a save")

	var path: String = "%s/market.tres" % _scratch_dir
	var saved: NewsBook = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as NewsBook
	var required: Array[StringName] = []
	for line: IndustryReport in saved.industry_reports:
		if line.id == &"d":
			required = line.requires
	assert_eq(required, [&"b", &"c"] as Array[StringName])
	var names: NewsChainNames = NewsChainNames.read(chart.chain_names_path)
	assert_eq(names.names, {&"a": "Oil crisis"} as Dictionary[StringName, String])


func test_update_report_shows_the_totals_and_opens_the_page_once() -> void:
	var chart: NewsChart = _chart()
	_show(chart, _example())
	chart.update_coverage_report()
	assert_eq(_reports_run, 1)
	assert_eq(_pages_opened, 1, "The first update opens the page")
	assert_eq(chart.status_text(), "Content coverage: 1 of 2 required slots written, 1 pending.")
	chart.update_coverage_report()
	assert_eq(_reports_run, 2)
	assert_eq(_pages_opened, 1, "Later updates do not open another browser tab")
	assert_string_contains(chart.status_text(), "Refresh the report page")


func test_update_report_says_unsaved_changes_are_not_in_it() -> void:
	# The report reads the books as saved (D348): an edit not saved yet is
	# not counted, and the status line has to say so.
	var chart: NewsChart = _chart()
	_show(chart, _example())
	chart.link(&"c", &"d")
	chart.update_coverage_report()
	assert_string_contains(chart.status_text(), "Unsaved changes are not in it")


func test_a_failed_report_says_so_and_opens_nothing() -> void:
	var chart: NewsChart = _chart()
	_show(chart, _example())
	_report_result = {&"ok": false, &"message": "The report did not update (Godot exited with code 1)."}
	chart.update_coverage_report()
	assert_eq(_pages_opened, 0)
	assert_eq(chart.status_text(), "The report did not update (Godot exited with code 1).")


func test_the_report_result_is_read_from_the_tools_output() -> void:
	var printed: String = "Godot Engine v4.7.2\nContent coverage: 107 of 739 required slots written, 632 pending.\nPage: C:/x.html\n"
	var good: Dictionary = NewsCoverageReport.result_of(0, printed)
	assert_true(good[&"ok"])
	assert_eq(good[&"message"], "Content coverage: 107 of 739 required slots written, 632 pending.")
	assert_false(NewsCoverageReport.result_of(1, printed)[&"ok"], "A non-zero exit is a failure")
	assert_false(NewsCoverageReport.result_of(0, "Page: C:/x.html\n")[&"ok"], "No totals line is a failure")


func test_the_report_runs_the_real_tool_in_its_own_process() -> void:
	# The button's real path: a headless Godot process on
	# tools/content_coverage.gd, writing the page where it is told (here under
	# user://, so nothing is written under res://).
	var page_path: String = _scratch_dir.path_join("content_coverage.html")
	var result: Dictionary = NewsCoverageReport.run(page_path)
	assert_true(result[&"ok"], str(result[&"message"]))
	assert_string_contains(str(result[&"message"]), "required slots written")
	assert_string_contains(FileAccess.get_file_as_string(page_path), "<html")


# The editor rewrites the report when it opens if the content is newer
# (decisions.md D363), as after news is pulled from the phone. File times are
# whole seconds, hence the waits.
func test_the_report_is_stale_when_missing_or_older_than_its_content() -> void:
	var page_path: String = _scratch_dir.path_join("report.html")
	var content_dir: String = _scratch_dir.path_join("content")
	DirAccess.make_dir_recursive_absolute(content_dir.path_join("news"))
	var book: String = content_dir.path_join("news/market.tres")
	var dirs: PackedStringArray = [content_dir]
	var files: PackedStringArray = []
	_write(book, "v1")
	assert_true(NewsCoverageReport.is_stale(page_path, dirs, files), "no page yet")
	OS.delay_msec(1100)
	_write(page_path, "<html>")
	assert_false(NewsCoverageReport.is_stale(page_path, dirs, files), "the page is newer than the books")
	OS.delay_msec(1100)
	_write(book, "v2, pulled from the phone")
	assert_true(NewsCoverageReport.is_stale(page_path, dirs, files), "a book in a folder below is newer")
	DirAccess.remove_absolute(book)
	DirAccess.remove_absolute(content_dir.path_join("news"))
	DirAccess.remove_absolute(content_dir)


func _write(path: String, text: String) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func test_nothing_is_written_until_save() -> void:
	var chart: NewsChart = _chart()
	_show(chart, _example())
	chart.link(&"c", &"d")
	chart.choose_chain(0)
	chart.rename_chain("Oil crisis")
	assert_false(FileAccess.file_exists("%s/market.tres" % _scratch_dir))
	assert_false(FileAccess.file_exists(chart.chain_names_path))


func test_a_requirement_picked_from_off_the_chart_is_put_on_it_with_its_arrow() -> void:
	# Found in the editor: the arrow was written but its other end was not on
	# the chart, so nothing could be seen.
	var chart: NewsChart = _chart()
	var editor: NewsBookEditor = _show(chart, _example())
	chart.box_for(&"c").selected = true
	var details: NewsDetailsPanel = chart.get_node("%DetailsPanel")
	details.requirement_added.emit(&"g")
	assert_eq(_requires(editor, &"c"), [&"a", &"g"] as Array[StringName])
	assert_not_null(chart.box_for(&"g"), "g is put on the chart")
	assert_has(chart.arrows(), PackedStringArray(["g", "c"]))
	assert_true(chart.box_for(&"c").selected, "c stays the one being edited")



# ------------------------------------------------- after the first run of section AA


func test_new_boxes_do_not_cover_one_another() -> void:
	# Found by hand: every new box appeared at the same spot, on top of the
	# first.
	var chart: NewsChart = _chart()
	_show(chart, _example())
	var details: NewsDetailsPanel = chart.get_node("%DetailsPanel")
	for word: String in ["one", "two", "three"]:
		chart.start_new_item(NewsKind.Value.INDUSTRY)
		details.field_changed.emit(&"text", word)
		details.create_pressed.emit()
		await wait_process_frames(2)
	var boxes: Array[NewsItemBox] = chart.boxes()
	assert_eq(boxes.size(), 8, "the chain of five and three new ones")
	for first: int in boxes.size():
		for second: int in range(first + 1, boxes.size()):
			var one: Rect2 = Rect2(boxes[first].position_offset, boxes[first].size)
			var other: Rect2 = Rect2(boxes[second].position_offset, boxes[second].size)
			assert_false(one.intersects(other), "%s and %s overlap" % [boxes[first].item_id, boxes[second].item_id])


func test_a_right_click_on_the_chart_offers_every_kind_and_makes_it_there() -> void:
	var chart: NewsChart = _chart()
	var editor: NewsBookEditor = _show(chart, _example())
	await wait_process_frames(2)
	var canvas: GraphEdit = chart.get_node("%Chart")
	var menu: PopupMenu = chart.get_node("%CreateMenu")
	assert_eq(menu.item_count, NewsKind.ALL.size())
	assert_eq(menu.get_item_text(0), "New market news")
	canvas.popup_request.emit(Vector2(700, 450))
	menu.id_pressed.emit(NewsKind.Value.WHISPER)
	var details: NewsDetailsPanel = chart.get_node("%DetailsPanel")
	assert_eq(details.title_text(), "New whisper")
	details.field_changed.emit(&"outcomes", NewsBands.bit(NewsBands.Outlook.FALLS))
	details.field_changed.emit(&"text", "Written by the test")
	details.create_pressed.emit()
	await wait_process_frames(2)
	var made: NewsItemBox = chart.box_for(&"whisp_company_falls_1")
	assert_not_null(made)
	var expected: Vector2 = (Vector2(700, 450) + canvas.scroll_offset) / canvas.zoom
	assert_eq(made.position_offset, expected, "where the right-click was")
	assert_not_null(editor.find(&"whisp_company_falls_1"))


func test_rows_put_each_item_below_everything_it_requires() -> void:
	var lines: Array[Resource] = _example()
	var graph: NewsGraph = NewsGraph.from_lines(lines)
	var ids: Array[StringName] = [&"a", &"b", &"c", &"d", &"e", &"h"]
	var rows: Array[Array] = NewsLayout.rows(graph, ids)
	assert_eq(rows, [[&"a", &"h"], [&"b", &"c"], [&"d", &"e"]] as Array[Array])


func test_a_free_spot_is_right_of_everything_at_the_top() -> void:
	var taken: Array[Rect2] = [Rect2(0, 100, 200, 50), Rect2(-300, 40, 100, 300)]
	assert_eq(NewsLayout.free_spot(taken), Vector2(200 + NewsLayout.COLUMN_GAP, 40))
	assert_eq(NewsLayout.free_spot([] as Array[Rect2]), Vector2.ZERO)


# ------------------------------------------------- after the second run of section AA


func test_arrange_centers_each_item_over_its_own_followers_as_a_tree() -> void:
	# Found by hand: the third row lined up in columns under the second row
	# instead of branching out under the one item it follows.
	var lines: Array[Resource] = [
		_item("m"),
		_item("c2", [&"m"]),
		_item("i", [&"m"]),
		_item("c3", [&"i"]),
		_item("c4", [&"i"]),
	]
	var ids: Array[StringName] = [&"m", &"c2", &"i", &"c3", &"c4"]
	var sizes: Dictionary[StringName, Vector2] = {}
	for id: StringName in ids:
		sizes[id] = Vector2(240, 100)
	var at: Dictionary[StringName, Vector2] = NewsLayout.positions(NewsGraph.from_lines(lines), ids, sizes)
	var gap: float = NewsLayout.COLUMN_GAP
	var row: float = 100 + NewsLayout.ROW_GAP
	assert_eq(at[&"c3"], Vector2(-120, 2 * row), "i's two followers side by side")
	assert_eq(at[&"c4"], Vector2(-120 + 240 + gap, 2 * row))
	assert_eq(at[&"i"], Vector2(20, row), "i centered over its followers")
	assert_eq(at[&"c2"], Vector2(-400, row), "c2 beside i's whole branch, not over c3")
	assert_eq(at[&"m"], Vector2(-120, 0), "m centered over everything under it")


func test_an_arrow_starts_from_the_box_pressed_first_whichever_dot() -> void:
	var chart: NewsChart = _chart()
	var editor: NewsBookEditor = _show(chart, _example())
	var canvas: NewsChartCanvas = chart.get_node("%Chart")
	# Pressed on c's top dot and let go on d's bottom dot: Godot reports d's
	# bottom joined to c's top, but c was pressed first, so d requires c.
	canvas.connection_drag_started.emit(&"c", 0, false)
	canvas.connection_request.emit(&"d", 0, &"c", 0)
	canvas.connection_drag_ended.emit()
	assert_eq(_requires(editor, &"d"), [&"b", &"c"] as Array[StringName])
	assert_eq(_requires(editor, &"c"), [&"a"] as Array[StringName], "not the other way round")


func test_letting_go_anywhere_on_a_box_draws_the_arrow_to_it() -> void:
	var chart: NewsChart = _chart()
	var editor: NewsBookEditor = _show(chart, _example())
	await wait_process_frames(2)
	var canvas: NewsChartCanvas = chart.get_node("%Chart")
	var d: NewsItemBox = chart.box_for(&"d")
	var middle_of_d: Vector2 = d.position + d.size * canvas.zoom / 2.0
	canvas.connection_drag_started.emit(&"c", 0, true)
	canvas.connection_to_empty.emit(&"c", 0, middle_of_d)
	canvas.connection_drag_ended.emit()
	assert_eq(_requires(editor, &"d"), [&"b", &"c"] as Array[StringName], "from the bottom dot")
	await wait_process_frames(2)
	canvas.connection_drag_started.emit(&"a", 0, false)
	canvas.connection_from_empty.emit(&"a", 0, middle_of_d)
	canvas.connection_drag_ended.emit()
	assert_eq(_requires(editor, &"d"), [&"b", &"c", &"a"] as Array[StringName], "and from the top dot")
	canvas.connection_to_empty.emit(&"c", 0, middle_of_d + Vector2(5000, 0))
	assert_eq(_requires(editor, &"d"), [&"b", &"c", &"a"] as Array[StringName], "let go on nothing: no arrow")


func test_the_dots_that_answer_the_mouse_are_the_top_and_bottom_middle() -> void:
	var chart: NewsChart = _chart()
	_show(chart, _example())
	await wait_process_frames(2)
	var canvas: NewsChartCanvas = chart.get_node("%Chart")
	var box: NewsItemBox = chart.box_for(&"a")
	var top: Vector2 = (box.position + NewsItemBox.top_dot(box.size) * canvas.zoom) / canvas.zoom
	var bottom: Vector2 = (box.position + NewsItemBox.bottom_dot(box.size) * canvas.zoom) / canvas.zoom
	var side: Vector2 = (box.position + box.get_output_port_position(0) * canvas.zoom) / canvas.zoom
	assert_true(canvas._is_in_input_hotzone(box, 0, top))
	assert_true(canvas._is_in_output_hotzone(box, 0, bottom))
	assert_false(canvas._is_in_output_hotzone(box, 0, side), "not Godot's side dot")
	assert_false(canvas._is_in_input_hotzone(box, 0, bottom))


func test_a_line_dragged_from_a_box_starts_at_the_dot_pressed() -> void:
	var chart: NewsChart = _chart()
	_show(chart, _example())
	await wait_process_frames(2)
	var canvas: NewsChartCanvas = chart.get_node("%Chart")
	var a: NewsItemBox = chart.box_for(&"a")
	var port: Vector2 = (a.position_offset + a.get_output_port_position(0)) * canvas.zoom
	var mouse: Vector2 = port + Vector2(300, 300)
	canvas.connection_drag_started.emit(&"a", 0, true)
	var points: PackedVector2Array = canvas._get_connection_line(port, mouse)
	canvas.connection_drag_ended.emit()
	assert_eq(points[0], (a.position_offset + NewsItemBox.bottom_dot(a.size)) * canvas.zoom)
	assert_eq(points[points.size() - 2], mouse, "head at the mouse")


func test_a_clicked_arrow_is_selected_and_delete_removes_it() -> void:
	var chart: NewsChart = _chart()
	var editor: NewsBookEditor = _show(chart, _example())
	await wait_process_frames(2)
	var canvas: NewsChartCanvas = chart.get_node("%Chart")
	var a: NewsItemBox = chart.box_for(&"a")
	var b: NewsItemBox = chart.box_for(&"b")
	var from_port: Vector2 = (a.position_offset + a.get_output_port_position(0)) * canvas.zoom
	var to_port: Vector2 = (b.position_offset + b.get_input_port_position(0)) * canvas.zoom
	var line: PackedVector2Array = canvas._get_connection_line(from_port, to_port)
	var on_it: Vector2 = line[(line.size() - 3) / 2] - canvas.scroll_offset
	assert_false(canvas.select_arrow_at(on_it + Vector2(0, 5000)), "nothing there")
	assert_true(canvas.select_arrow_at(on_it), "on the line")
	assert_eq(canvas.selected_arrow(), [&"a", &"b"] as Array[StringName])
	canvas.delete_nodes_request.emit([] as Array[StringName])
	assert_eq(_requires(editor, &"b"), [] as Array[StringName], "b no longer requires a")
	assert_does_not_have(chart.arrows(), PackedStringArray(["a", "b"]))


# ------------------------------------------------- after the third run of section AA


func test_a_dragged_line_runs_dot_to_dot_when_the_chart_is_scrolled() -> void:
	# Found by hand: once the chart had been scrolled, the line being dragged
	# was drawn from the side of one box to the side of the other. Godot hands
	# the dragged line over shifted by the scroll, unlike a finished arrow.
	var chart: NewsChart = _chart()
	_show(chart, _example())
	await wait_process_frames(2)
	var canvas: NewsChartCanvas = chart.get_node("%Chart")
	canvas.scroll_offset = Vector2(-321, 77)
	await wait_process_frames(2)
	var shift: Vector2 = -canvas.scroll_offset
	var a: NewsItemBox = chart.box_for(&"a")
	var d: NewsItemBox = chart.box_for(&"d")
	var a_bottom: Vector2 = (a.position_offset + NewsItemBox.bottom_dot(a.size)) * canvas.zoom + shift
	var d_top: Vector2 = (d.position_offset + NewsItemBox.top_dot(d.size)) * canvas.zoom + shift
	var a_port: Vector2 = (a.position_offset + a.get_output_port_position(0)) * canvas.zoom + shift
	var d_port: Vector2 = (d.position_offset + d.get_input_port_position(0)) * canvas.zoom + shift
	var mouse: Vector2 = a_port + Vector2(30, 200)
	canvas.connection_drag_started.emit(&"a", 0, true)
	var free: PackedVector2Array = canvas._get_connection_line(a_port, mouse)
	var snapped: PackedVector2Array = canvas._get_connection_line(a_port, d_port)
	canvas.connection_drag_ended.emit()
	assert_eq(free[0], a_bottom, "from the bottom dot pressed")
	assert_eq(free[free.size() - 2], mouse, "to the mouse")
	assert_eq(snapped[0], a_bottom)
	assert_eq(snapped[snapped.size() - 2], d_top, "on d's top dot, not its side")


func test_a_line_dragged_from_a_top_dot_has_its_head_on_the_other_box() -> void:
	var chart: NewsChart = _chart()
	_show(chart, _example())
	await wait_process_frames(2)
	var canvas: NewsChartCanvas = chart.get_node("%Chart")
	var shift: Vector2 = -canvas.scroll_offset
	var d: NewsItemBox = chart.box_for(&"d")
	var c: NewsItemBox = chart.box_for(&"c")
	var d_port: Vector2 = (d.position_offset + d.get_input_port_position(0)) * canvas.zoom + shift
	var c_port: Vector2 = (c.position_offset + c.get_output_port_position(0)) * canvas.zoom + shift
	# Godot draws a drag from an incoming dot from the other box's outgoing dot.
	canvas.connection_drag_started.emit(&"d", 0, false)
	var points: PackedVector2Array = canvas._get_connection_line(c_port, d_port)
	canvas.connection_drag_ended.emit()
	assert_eq(points[0], (d.position_offset + NewsItemBox.top_dot(d.size)) * canvas.zoom + shift, "from d's top dot, pressed")
	assert_eq(points[points.size() - 2], (c.position_offset + NewsItemBox.bottom_dot(c.size)) * canvas.zoom + shift, "head on c's bottom dot")


func test_a_line_whose_button_was_let_go_elsewhere_ends_when_the_mouse_moves() -> void:
	# Found by hand: a screenshot taken mid-drag took the button's release, and
	# the line stayed on the mouse until the next click.
	var chart: NewsChart = _chart()
	_show(chart, _example())
	var canvas: NewsChartCanvas = chart.get_node("%Chart")
	canvas.connection_drag_started.emit(&"a", 0, true)
	var held: InputEventMouseMotion = InputEventMouseMotion.new()
	held.button_mask = MOUSE_BUTTON_MASK_LEFT
	canvas._input(held)
	assert_eq(canvas._dragged_from, &"a", "still drawing while the button is held")
	canvas._input(InputEventMouseMotion.new())
	assert_eq(canvas._dragged_from, &"", "ended once it is not")
	# Here Godot itself was never drawing a line, since the drag was only
	# signalled, so ending it makes Godot say so. In the editor it is drawing.
	assert_engine_error("connecting", "Godot had no line of its own to end")


# ------------------------------------------------- after the fourth run of section AA


func test_the_selected_arrow_is_drawn_in_its_own_color() -> void:
	# Found by hand: selecting an arrow left it looking like every other one.
	# Godot colors a selected connection with the "activity" theme color,
	# which is white by default, like the arrows. GUT's window is too small for
	# the lines to be drawn, so the line's own color was checked once in a
	# headless editor run instead (D229).
	var chart: NewsChart = _chart()
	_show(chart, _example())
	var canvas: NewsChartCanvas = chart.get_node("%Chart")
	assert_eq(canvas.get_theme_color(&"activity"), NewsChartCanvas.SELECTED_COLOR)
	# An arrow is drawn in the colors of the dots it joins, so the selected
	# color must differ from the colors the boxes really give their dots, not
	# from a constant (docs/test-audit.md FH15).
	var above: NewsItemBox = chart.box_for(&"a")
	var below: NewsItemBox = chart.box_for(&"b")
	var arrow_colors: Array[Color] = [
		above.get_slot_color_right(NewsItemBox.LINK_SLOT),
		below.get_slot_color_left(NewsItemBox.LINK_SLOT),
		above.get_slot_color_right(NewsItemBox.SAME_YEAR_SLOT),
		below.get_slot_color_left(NewsItemBox.SAME_YEAR_SLOT),
	]
	for color: Color in arrow_colors:
		assert_ne(canvas.get_theme_color(&"activity"), color, "not an arrow's own color")


# ------------------------------------------------------- Phase 4: deleting (D230, D231)


func _confirm(chart: NewsChart) -> NewsDeleteConfirm:
	return chart.get_node("%DeleteConfirm")


## GUT's headless window is 64 pixels square, too small for the question, and
## Godot reports a dialog that does not fit as an error. The window is made
## larger for the test and put back after it.
func _room_for_a_dialog() -> void:
	_window_size = get_tree().root.size
	get_tree().root.size = Vector2i(1600, 1000)


func test_delete_resource_asks_first_even_with_no_arrows() -> void:
	_room_for_a_dialog()
	var chart: NewsChart = _chart()
	var editor: NewsBookEditor = _show(chart, _example())
	chart.add_to_chart(&"h", Vector2(900, 0))
	chart.delete_item(&"h")
	var confirm: NewsDeleteConfirm = _confirm(chart)
	assert_true(confirm.visible, "always asked")
	assert_eq(confirm.title, "Delete resource")
	assert_eq(confirm.asked_action(), NewsDeleteConfirm.Action.DELETE_RESOURCE)
	assert_not_null(editor.find(&"h"), "nothing deleted while asking")
	confirm.confirmed.emit()
	assert_null(editor.find(&"h"))
	assert_null(chart.box_for(&"h"), "its box is gone")
	assert_false(chart.news_item_labels().has("h"))
	assert_true(editor.retired_ids.has(&"h"), "its id is retired")
	assert_string_contains(chart.status_text(), "news_retired_ids.txt")


func test_delete_resource_names_the_linked_items_and_removes_only_their_arrows() -> void:
	_room_for_a_dialog()
	var chart: NewsChart = _chart()
	var editor: NewsBookEditor = _show(chart, _example())
	var confirm: NewsDeleteConfirm = _confirm(chart)
	chart.delete_item(&"b")
	for linked: String in ["a", "d", "e"]:
		assert_string_contains(confirm.dialog_text, "\n%s" % linked, "names %s" % linked)
	confirm.confirmed.emit()
	assert_null(editor.find(&"b"))
	assert_eq(_requires(editor, &"d"), [] as Array[StringName], "the arrow to d is gone")
	assert_eq(_requires(editor, &"e"), [&"no_such_item"] as Array[StringName], "e keeps its other requirement")
	assert_eq(_requires(editor, &"c"), [&"a"] as Array[StringName], "other arrows are untouched")


func test_cancelling_the_question_changes_nothing() -> void:
	_room_for_a_dialog()
	var chart: NewsChart = _chart()
	var editor: NewsBookEditor = _show(chart, _example())
	chart.delete_item(&"b")
	_confirm(chart).canceled.emit()
	chart.remove_from_tree(&"b")
	_confirm(chart).canceled.emit()
	assert_not_null(editor.find(&"b"))
	assert_eq(_requires(editor, &"d"), [&"b"] as Array[StringName])
	assert_not_null(chart.box_for(&"b"))
	assert_eq(_confirm(chart).asked_id(), &"")
	assert_false(chart.has_unsaved_changes())


func test_remove_from_tree_asks_then_cuts_the_arrows_and_keeps_the_item() -> void:
	# The owner's example: B in the middle of A to B to D. Nothing is joined
	# around B, so D drops out of the chain.
	_room_for_a_dialog()
	var chart: NewsChart = _chart()
	var editor: NewsBookEditor = _show(chart, _example())
	var confirm: NewsDeleteConfirm = _confirm(chart)
	chart.remove_from_tree(&"b")
	assert_true(confirm.visible, "b has arrows, so it asks")
	assert_eq(confirm.title, "Remove from tree")
	assert_string_contains(confirm.dialog_text, "stays in its book")
	confirm.confirmed.emit()
	assert_not_null(editor.find(&"b"), "still in its book")
	assert_false(editor.retired_ids.has(&"b"), "and not retired")
	assert_eq(_requires(editor, &"b"), [] as Array[StringName], "it requires nothing now")
	assert_eq(_requires(editor, &"d"), [] as Array[StringName], "d does not require a instead")
	assert_eq(_requires(editor, &"e"), [&"no_such_item"] as Array[StringName], "e keeps what is not an arrow")
	assert_null(chart.box_for(&"b"), "its box is off the chart")
	assert_true(chart.news_item_labels().has("b"), "but it is still in the news item list")
	assert_eq(_requires(editor, &"c"), [&"a"] as Array[StringName], "other arrows are untouched")


func test_remove_from_tree_with_no_arrows_takes_the_box_off_without_asking() -> void:
	var chart: NewsChart = _chart()
	var editor: NewsBookEditor = _show(chart, _example())
	chart.add_to_chart(&"h", Vector2(900, 0))
	chart.remove_from_tree(&"h")
	assert_false(_confirm(chart).visible, "nothing to lose, so no question")
	assert_null(chart.box_for(&"h"))
	assert_not_null(editor.find(&"h"))
	assert_true(chart.undo(), "a box taken off can be put back")
	assert_not_null(chart.box_for(&"h"))


func test_delete_with_a_box_selected_removes_it_from_the_tree() -> void:
	_room_for_a_dialog()
	var chart: NewsChart = _chart()
	var editor: NewsBookEditor = _show(chart, _example())
	var canvas: NewsChartCanvas = chart.get_node("%Chart")
	canvas.delete_nodes_request.emit([&"d"] as Array[StringName])
	assert_eq(_confirm(chart).asked_action(), NewsDeleteConfirm.Action.REMOVE_FROM_TREE)
	_confirm(chart).confirmed.emit()
	assert_not_null(editor.find(&"d"), "not deleted")
	assert_null(chart.box_for(&"d"))
	assert_eq(_requires(editor, &"d"), [] as Array[StringName])


func test_delete_with_two_boxes_selected_changes_nothing_and_says_why() -> void:
	var chart: NewsChart = _chart()
	var editor: NewsBookEditor = _show(chart, _example())
	var canvas: NewsChartCanvas = chart.get_node("%Chart")
	canvas.delete_nodes_request.emit([&"c", &"d"] as Array[StringName])
	assert_not_null(chart.box_for(&"c"))
	assert_not_null(chart.box_for(&"d"))
	assert_eq(_requires(editor, &"d"), [&"b"] as Array[StringName])
	assert_string_contains(chart.status_text(), "Select one box")


func test_clicking_a_box_after_an_arrow_makes_delete_mean_the_box() -> void:
	# Found while building Phase 4: a selected arrow stayed selected when a box
	# was clicked, so Delete removed the arrow chosen earlier, not the box.
	_room_for_a_dialog()
	var chart: NewsChart = _chart()
	var editor: NewsBookEditor = _show(chart, _example())
	await wait_process_frames(2)
	var canvas: NewsChartCanvas = chart.get_node("%Chart")
	var a: NewsItemBox = chart.box_for(&"a")
	var b: NewsItemBox = chart.box_for(&"b")
	var from_port: Vector2 = (a.position_offset + a.get_output_port_position(0)) * canvas.zoom
	var to_port: Vector2 = (b.position_offset + b.get_input_port_position(0)) * canvas.zoom
	var line: PackedVector2Array = canvas._get_connection_line(from_port, to_port)
	assert_true(canvas.select_arrow_at(line[(line.size() - 3) / 2] - canvas.scroll_offset))
	canvas.node_selected.emit(chart.box_for(&"c"))
	assert_eq(canvas.selected_arrow(), [] as Array[StringName], "the arrow is no longer selected")
	canvas.delete_nodes_request.emit([&"c"] as Array[StringName])
	_confirm(chart).confirmed.emit()
	assert_null(chart.box_for(&"c"), "the box came off")
	assert_eq(_requires(editor, &"b"), [&"a"] as Array[StringName], "the arrow is still there")


func test_a_right_clicked_box_offers_delete_resource_and_remove_from_tree() -> void:
	_room_for_a_dialog()
	var chart: NewsChart = _chart()
	_show(chart, _example())
	var menu: PopupMenu = chart.get_node("%BoxMenu")
	chart.box_for(&"d").menu_requested.emit(&"d", Vector2(10, 10))
	assert_true(menu.visible)
	assert_eq(menu.get_item_text(0), "Delete resource")
	assert_eq(menu.get_item_text(1), "Remove from tree")
	assert_eq(chart.edited_item().get("id"), &"d", "the box right-clicked is selected")
	menu.id_pressed.emit(NewsChart.BoxAction.DELETE_RESOURCE)
	assert_eq(_confirm(chart).asked_action(), NewsDeleteConfirm.Action.DELETE_RESOURCE)
	_confirm(chart).canceled.emit()
	menu.hide()
	chart.box_for(&"d").menu_requested.emit(&"d", Vector2(10, 10))
	menu.id_pressed.emit(NewsChart.BoxAction.REMOVE_FROM_TREE)
	assert_eq(_confirm(chart).asked_action(), NewsDeleteConfirm.Action.REMOVE_FROM_TREE)
	_confirm(chart).canceled.emit()
	menu.hide()


func test_a_right_click_on_a_box_asks_for_its_menu() -> void:
	_room_for_a_dialog()
	var chart: NewsChart = _chart()
	_show(chart, _example())
	var box: NewsItemBox = chart.box_for(&"a")
	watch_signals(box)
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_RIGHT
	click.pressed = true
	box._gui_input(click)
	assert_signal_emitted(box, "menu_requested")
	chart.get_node("%BoxMenu").hide()


func test_the_details_panel_has_no_delete_button() -> void:
	var chart: NewsChart = _chart()
	_show(chart, _example())
	chart.choose_item(&"h")
	var details: NewsDetailsPanel = chart.get_node("%DetailsPanel")
	assert_null(details.get_node_or_null("%DeleteButton"), "deleting is the box's right-click menu")
	# By its words as well as its name, so a renamed one is still found
	# (docs/test-audit.md FH16).
	for node: Node in details.find_children("*", "Button", true, false):
		var button: Button = node as Button
		assert_false(button.text.to_lower().contains("delete"), "%s is not a delete button" % button.name)


func test_save_writes_the_retired_ids() -> void:
	_room_for_a_dialog()
	var chart: NewsChart = _chart()
	_show(chart, _example())
	chart.delete_item(&"h")
	_confirm(chart).confirmed.emit()
	assert_eq(chart.save(), [] as Array[String])
	assert_eq(ContentLibrary.read_retired_news_ids(chart.retired_ids_path), [&"h"] as Array[StringName])
	assert_false(chart.has_unsaved_changes())


func test_the_question_says_what_each_action_does() -> void:
	_room_for_a_dialog()
	var scene: PackedScene = load("res://addons/news_flow_chart/ui/delete_confirm.tscn") as PackedScene
	var confirm: NewsDeleteConfirm = scene.instantiate() as NewsDeleteConfirm
	add_child_autofree(confirm)
	watch_signals(confirm)
	confirm.ask(&"b", [&"a", &"d"] as Array[StringName], NewsDeleteConfirm.Action.DELETE_RESOURCE)
	assert_true(confirm.visible)
	assert_string_contains(confirm.dialog_text, "Delete b from its book?")
	assert_string_contains(confirm.dialog_text, "a\nd")
	assert_string_contains(confirm.dialog_text, "retired")
	assert_eq(confirm.ok_button_text, "Delete")
	confirm.confirmed.emit()
	assert_signal_emitted_with_parameters(confirm, "action_confirmed", [&"b", NewsDeleteConfirm.Action.DELETE_RESOURCE])
	confirm.confirmed.emit()
	assert_signal_emit_count(confirm, "action_confirmed", 1, "answered once, not again")
	var removing: String = NewsDeleteConfirm.question_for(&"b", [] as Array[StringName], NewsDeleteConfirm.Action.REMOVE_FROM_TREE)
	assert_string_contains(removing, "stays in its book")
	assert_false(removing.contains("retired"), "removing retires nothing")


# ------------------------------------------------------- Phase 4: undo and redo


func test_undo_and_redo_a_created_item() -> void:
	var chart: NewsChart = _chart()
	var editor: NewsBookEditor = _show(chart, _example())
	chart.start_new_item(NewsKind.Value.INDUSTRY)
	chart.create_draft()
	var id: StringName = chart.edited_item().get("id")
	assert_not_null(editor.find(id))
	assert_true(chart.undo())
	assert_null(editor.find(id), "undone")
	assert_null(chart.box_for(id))
	assert_true(chart.redo())
	assert_not_null(editor.find(id), "redone")
	assert_not_null(chart.box_for(id))
	assert_false(chart.redo(), "nothing more to redo")


func test_undo_a_delete_puts_back_the_item_its_arrows_and_its_id() -> void:
	_room_for_a_dialog()
	var chart: NewsChart = _chart()
	var editor: NewsBookEditor = _show(chart, _example())
	await wait_process_frames(2)
	var place: Vector2 = chart.box_for(&"b").position_offset
	var b: Resource = editor.find(&"b")
	chart.delete_item(&"b")
	_confirm(chart).confirmed.emit()
	assert_true(chart.undo())
	assert_same(editor.find(&"b"), b, "the same item")
	assert_eq(_requires(editor, &"d"), [&"b"] as Array[StringName])
	assert_false(editor.retired_ids.has(&"b"), "its id is not retired")
	assert_not_null(chart.box_for(&"b"), "its box is back")
	assert_eq(chart.box_for(&"b").position_offset, place, "where it was")
	assert_has(chart.arrows(), PackedStringArray(["b", "d"]))
	assert_true(chart.redo())
	assert_null(editor.find(&"b"), "deleted again, without asking again")
	assert_true(editor.retired_ids.has(&"b"))


func test_undo_remove_from_tree_puts_back_its_arrows_and_its_box() -> void:
	_room_for_a_dialog()
	var chart: NewsChart = _chart()
	var editor: NewsBookEditor = _show(chart, _example())
	await wait_process_frames(2)
	var place: Vector2 = chart.box_for(&"b").position_offset
	chart.remove_from_tree(&"b")
	_confirm(chart).confirmed.emit()
	assert_true(chart.undo())
	assert_eq(_requires(editor, &"b"), [&"a"] as Array[StringName])
	assert_eq(_requires(editor, &"d"), [&"b"] as Array[StringName])
	assert_eq(chart.box_for(&"b").position_offset, place, "its box where it was")
	assert_true(chart.redo())
	assert_null(chart.box_for(&"b"), "removed again, without asking again")
	assert_eq(_requires(editor, &"d"), [] as Array[StringName])


func test_undo_and_redo_a_field_change() -> void:
	var chart: NewsChart = _chart()
	var editor: NewsBookEditor = _one_market_item(chart)
	var details: NewsDetailsPanel = chart.get_node("%DetailsPanel")
	var mood: OptionButton = details.control_for(&"mood")
	mood.select(1)
	mood.item_selected.emit(1)
	assert_eq(editor.find(&"mkt_bear_crash_9").get("mood"), NewsBands.Mood.BULL)
	assert_true(chart.undo())
	assert_eq(editor.find(&"mkt_bear_crash_9").get("mood"), NewsBands.Mood.BEAR)
	var shown: OptionButton = details.control_for(&"mood")
	assert_eq(shown.get_item_text(shown.selected), "Bear", "the panel shows it")
	assert_true(chart.redo())
	assert_eq(editor.find(&"mkt_bear_crash_9").get("mood"), NewsBands.Mood.BULL)


func test_typing_in_one_box_is_undone_in_one_step() -> void:
	var chart: NewsChart = _chart()
	var editor: NewsBookEditor = _one_market_item(chart)
	for typed: String in ["S", "So", "Som"]:
		chart.set_field(&"headline", typed)
	assert_eq(editor.find(&"mkt_bear_crash_9").get("headline"), "Som")
	assert_true(chart.undo())
	assert_eq(editor.find(&"mkt_bear_crash_9").get("headline"), "Some words", "all of the typing")
	assert_false(chart.undo(), "it was one edit")


func test_undo_and_redo_an_arrow_drawn_and_one_removed() -> void:
	var chart: NewsChart = _chart()
	var editor: NewsBookEditor = _show(chart, _example())
	chart.link(&"c", &"d")
	chart.unlink(&"a", &"b")
	assert_true(chart.undo())
	assert_eq(_requires(editor, &"b"), [&"a"] as Array[StringName], "the removed arrow is back")
	assert_has(chart.arrows(), PackedStringArray(["a", "b"]))
	assert_true(chart.undo())
	assert_eq(_requires(editor, &"d"), [&"b"] as Array[StringName], "the drawn arrow is gone")
	assert_does_not_have(chart.arrows(), PackedStringArray(["c", "d"]))
	assert_true(chart.redo())
	assert_eq(_requires(editor, &"d"), [&"b", &"c"] as Array[StringName])


func test_a_refused_arrow_is_not_an_edit_to_undo() -> void:
	var chart: NewsChart = _chart()
	_show(chart, _example())
	chart.link(&"d", &"a")
	assert_false(chart.undo(), "the loop was refused, so nothing happened")


func test_undo_and_redo_a_chain_rename() -> void:
	var chart: NewsChart = _chart()
	_show(chart, _example())
	chart.choose_chain(1)
	chart.rename_chain("Oil crisis")
	assert_true(chart.undo())
	assert_eq(chart.chain_labels(), PackedStringArray(["a", "f"]))
	assert_true(chart.redo())
	assert_eq(chart.chain_labels(), PackedStringArray(["a", "Oil crisis"]))


func test_in_the_editor_each_edit_is_handed_to_its_history() -> void:
	# The plugin sets `record_edit` to put each edit into the editor's own
	# history, which exists only in the running editor. This stands in for it.
	var chart: NewsChart = _chart()
	var editor: NewsBookEditor = _show(chart, _example())
	var recorded: Array[Array] = []
	chart.record_edit = _record_into.bind(recorded)
	chart.link(&"c", &"d")
	assert_eq(recorded.size(), 1)
	assert_eq(recorded[0][0], "Draw arrow c to d")
	assert_false(chart.undo(), "the tab's own history was not used")
	chart.apply_snapshot(recorded[0][1])
	assert_eq(_requires(editor, &"d"), [&"b"] as Array[StringName], "the state before puts it back")
	chart.apply_snapshot(recorded[0][2])
	assert_eq(_requires(editor, &"d"), [&"b", &"c"] as Array[StringName], "the state after makes it again")


func _record_into(action: String, before: Dictionary, after: Dictionary, merge_key: String, into: Array[Array]) -> void:
	into.append([action, before, after, merge_key])


# ------------------------------------------------------------ filters (Phase 5)


## The example's chains, plus an energy headline in a chain of its own and a
## lone pillows company news, for the filter.
func _filter_example() -> Array[Resource]:
	var lines: Array[Resource] = _example()
	var energy: IndustryReport = _item("ind_energy_down_1")
	energy.industry_id = &"energy"
	lines.append(energy)
	lines.append(_item("ind_energy_follow_1", [&"ind_energy_down_1"]))
	var pillows: CompanyNews = CompanyNews.new()
	pillows.id = &"cnews_pillows_up_1"
	pillows.company_id = &"pillows"
	lines.append(pillows)
	return lines


func test_a_filter_narrows_the_news_item_list_and_the_chain_list() -> void:
	var chart: NewsChart = _chart()
	_show(chart, _filter_example())
	var filter: NewsFilter = NewsFilter.new()
	filter.subject = &"energy"
	filter.subject_is_industry = true
	chart.set_filter(filter)
	assert_eq(chart.news_item_labels(), PackedStringArray(["ind_energy_down_1"]))
	assert_eq(chart.chain_labels(), PackedStringArray(["ind_energy_down_1"]), "a chain with a match in it")
	filter = NewsFilter.new()
	filter.kind = NewsKind.Value.COMPANY
	chart.set_filter(filter)
	assert_eq(chart.news_item_labels(), PackedStringArray(["cnews_pillows_up_1"]))
	assert_eq(chart.chain_labels(), PackedStringArray([]), "it is in no chain")


func test_a_filter_leaves_the_chart_alone_and_choosing_a_listed_chain_still_works() -> void:
	var chart: NewsChart = _chart()
	_show(chart, _filter_example())
	var filter: NewsFilter = NewsFilter.new()
	filter.subject = &"energy"
	filter.subject_is_industry = true
	chart.set_filter(filter)
	assert_eq(_box_ids(chart), PackedStringArray(["a", "b", "c", "d", "e"]), "the chart is as it was")
	chart.choose_chain(0)
	assert_eq(_box_ids(chart), PackedStringArray(["ind_energy_down_1", "ind_energy_follow_1"]))


func test_show_all_on_chart_shows_every_match_and_the_arrows_between_them() -> void:
	var chart: NewsChart = _chart()
	_show(chart, _filter_example())
	chart.search("words of")
	var filter: NewsFilter = NewsFilter.new()
	filter.kind = NewsKind.Value.INDUSTRY
	chart.set_filter(filter)
	var button: Button = chart.get_node("%ShowAllButton")
	button.pressed.emit()
	assert_eq(_box_ids(chart), PackedStringArray(["a", "b", "c", "d", "e", "f", "g", "h", "ind_energy_down_1", "ind_energy_follow_1"]),
		"the search applies too: the company news has no words")
	assert_true(chart.arrows().has(PackedStringArray(["f", "g"])))
	assert_true(chart.arrows().has(PackedStringArray(["ind_energy_down_1", "ind_energy_follow_1"])))


func test_the_filter_strip_lists_the_subjects_and_its_controls_filter() -> void:
	var chart: NewsChart = _chart()
	_show(chart, _filter_example())
	var subject: OptionButton = chart.get_node("%SubjectFilter")
	var library: ContentLibrary = NewsFieldChoices.library_from_files()
	assert_eq(subject.item_count, 1 + library.industries.size() + library.companies.size())
	var pillows_index: int = -1
	for index: int in subject.item_count:
		if subject.get_item_metadata(index) == "company:pillows":
			pillows_index = index
	assert_gt(pillows_index, 0)
	subject.select(pillows_index)
	subject.item_selected.emit(pillows_index)
	assert_eq(chart.news_item_labels(), PackedStringArray(["cnews_pillows_up_1"]))
	var include_any: CheckBox = chart.get_node("%IncludeAnyCheck")
	include_any.button_pressed = true
	assert_eq(chart.news_item_labels(), PackedStringArray(["cnews_pillows_up_1"]), "nothing else could be about pillows")
	var kind: OptionButton = chart.get_node("%KindFilter")
	kind.select(1)
	kind.item_selected.emit(1)
	assert_eq(chart.news_item_labels(), PackedStringArray([]), "market news only, and none aims at pillows")


# ------------------------------------------------- several moves (Phase 6)


func test_moves_are_checkboxes_and_ticking_two_sets_both() -> void:
	var market: MarketNews = MarketNews.new()
	market.id = &"mkt_bear_crash_9"
	market.mood = NewsBands.Mood.BEAR
	market.moves = NewsBands.bit(NewsBands.Move.CRASH)
	market.headline = "Words"
	var chart: NewsChart = _chart()
	var editor: NewsBookEditor = _show(chart, [market] as Array[Resource])
	chart.choose_item(&"mkt_bear_crash_9")
	chart.box_for(&"mkt_bear_crash_9").selected = true
	var details: NewsDetailsPanel = chart.get_node("%DetailsPanel")
	var box: HFlowContainer = details.control_for(&"moves") as HFlowContainer
	assert_not_null(box, "a row of checkboxes")
	var names: PackedStringArray = []
	for check: Node in box.get_children():
		names.append((check as CheckBox).text)
	assert_eq(names, PackedStringArray(["Crash", "Down", "Flat", "Up", "Surge"]))
	assert_eq(details.shown_fields()["Moves"], "Crash")
	(box.get_child(1) as CheckBox).button_pressed = true
	var line: MarketNews = editor.graph().line(&"mkt_bear_crash_9") as MarketNews
	assert_eq(line.moves, NewsBands.bit(NewsBands.Move.CRASH) | NewsBands.bit(NewsBands.Move.DOWN))
	assert_eq(chart.box_for(&"mkt_bear_crash_9").conditions_text(), "Mood: Bear  ·  Move: Crash, Down")
	assert_eq(line.mood, NewsBands.Mood.BEAR, "nothing else changed")


func test_a_new_item_with_two_moves_gets_both_in_its_id() -> void:
	var chart: NewsChart = _chart()
	_show(chart, [] as Array[Resource])
	chart.start_new_item(NewsKind.Value.COMPANY)
	chart.set_field(&"moves", NewsBands.bit(NewsBands.Move.CRASH) | NewsBands.bit(NewsBands.Move.DOWN))
	chart.set_field(&"text", "Words")
	chart.create_draft()
	assert_true(chart.news_item_labels().has("cnews_any_crash_down_1"), "any company: the market book, the one shown")


# ------------------------------------- any company of one industry (Phase 7)


func test_choosing_any_energy_company_sets_the_industry_and_the_box_says_so() -> void:
	var news: CompanyNews = CompanyNews.new()
	news.id = &"cnews_any_up_9"
	news.moves = NewsBands.bit(NewsBands.Move.UP)
	news.text = "Words"
	var chart: NewsChart = _chart()
	var editor: NewsBookEditor = _show(chart, [news] as Array[Resource])
	chart.choose_item(&"cnews_any_up_9")
	chart.box_for(&"cnews_any_up_9").selected = true
	var details: NewsDetailsPanel = chart.get_node("%DetailsPanel")
	assert_false(details.shown_fields().has("Industry Id"), "set through the company dropdown")
	var option: OptionButton = details.control_for(&"company_id") as OptionButton
	var index: int = -1
	for each: int in option.item_count:
		if option.get_item_text(each).begins_with("Any Energy company"):
			index = each
	assert_gt(index, 0)
	option.select(index)
	option.item_selected.emit(index)
	var line: CompanyNews = editor.graph().line(&"cnews_any_up_9") as CompanyNews
	assert_eq(line.industry_id, &"energy")
	assert_eq(line.company_id, &"")
	assert_eq(chart.box_for(&"cnews_any_up_9").conditions_text(), "Company: (any)  ·  Industry: energy  ·  Move: Up")
	assert_true(chart.undo())
	assert_eq(line.industry_id, &"", "one edit, undone as one")


# ------------------------------------------- required same year (Phase 8)


## Market news m, company news c and d, chatter t: the kinds a same-year arrow
## joins.
func _same_year_example() -> Array[Resource]:
	var market: MarketNews = MarketNews.new()
	market.id = &"m"
	market.headline = "Words of m"
	var company: CompanyNews = CompanyNews.new()
	company.id = &"c"
	company.company_id = &"stryker"
	company.text = "Words of c"
	var other: CompanyNews = CompanyNews.new()
	other.id = &"d"
	other.company_id = &"stryker"
	other.text = "Words of d"
	var chatter: NpcChatter = NpcChatter.new()
	chatter.id = &"t"
	chatter.text = "Words of t"
	var lines: Array[Resource] = [market, company, other, chatter]
	return lines


func test_a_box_has_side_dots_of_their_own_kind() -> void:
	var chart: NewsChart = _chart()
	_show(chart, _same_year_example())
	chart.show_all_matches()
	await wait_process_frames(2)
	var box: NewsItemBox = chart.box_for(&"c")
	assert_eq(box.get_input_port_count(), 2, "the top dot's slot and the same-year slot")
	assert_eq(box.get_input_port_type(NewsItemBox.SAME_YEAR_PORT), NewsItemBox.SAME_YEAR_TYPE)
	assert_eq(box.get_output_port_type(NewsItemBox.SAME_YEAR_PORT), NewsItemBox.SAME_YEAR_TYPE)
	assert_eq(box.get_input_port_color(NewsItemBox.SAME_YEAR_PORT), NewsItemBox.SAME_YEAR_COLOR)
	assert_ne(box.get_input_port_type(NewsItemBox.LINK_SLOT), NewsItemBox.SAME_YEAR_TYPE, "so Godot never joins a side dot to a top one")


func test_drawing_a_same_year_arrow_sets_the_list_and_one_undo_takes_it_back() -> void:
	var chart: NewsChart = _chart()
	var editor: NewsBookEditor = _show(chart, _same_year_example())
	chart.show_all_matches()
	await wait_process_frames(2)
	var canvas: NewsChartCanvas = chart.get_node("%Chart")
	canvas.connection_request.emit(&"m", NewsItemBox.SAME_YEAR_PORT, &"c", NewsItemBox.SAME_YEAR_PORT)
	assert_eq(SameYearRules.leaders_of(editor.find(&"c")), [&"m"] as Array[StringName])
	assert_eq(chart.same_year_arrows(), [PackedStringArray(["m", "c"])] as Array[PackedStringArray])
	assert_eq(chart.arrows(), [] as Array[PackedStringArray], "not an earlier-year arrow")
	assert_eq((editor.find(&"c") as CompanyNews).requires, [] as Array[StringName])
	assert_true(chart.undo())
	assert_eq(SameYearRules.leaders_of(editor.find(&"c")), [] as Array[StringName])
	assert_eq(chart.same_year_arrows(), [] as Array[PackedStringArray])


func test_a_same_year_arrow_between_kinds_that_cannot_is_refused_and_says_why() -> void:
	var chart: NewsChart = _chart()
	var editor: NewsBookEditor = _show(chart, _same_year_example())
	chart.show_all_matches()
	await wait_process_frames(2)
	var canvas: NewsChartCanvas = chart.get_node("%Chart")
	canvas.connection_request.emit(&"c", NewsItemBox.SAME_YEAR_PORT, &"d", NewsItemBox.SAME_YEAR_PORT)
	assert_eq(SameYearRules.leaders_of(editor.find(&"d")), [] as Array[StringName])
	assert_string_contains(chart.status_text(), "Company news cannot require company news")


func test_deleting_a_selected_same_year_arrow_removes_only_it() -> void:
	var chart: NewsChart = _chart()
	var editor: NewsBookEditor = _show(chart, _same_year_example())
	chart.link(&"m", &"c")
	chart.link_same_year(&"m", &"c")
	chart.show_all_matches()
	await wait_process_frames(2)
	var canvas: NewsChartCanvas = chart.get_node("%Chart")
	canvas.same_year_delete_requested.emit(&"m", &"c")
	assert_eq(SameYearRules.leaders_of(editor.find(&"c")), [] as Array[StringName])
	assert_eq((editor.find(&"c") as CompanyNews).requires, [&"m"] as Array[StringName], "the earlier-year arrow stays")


func test_the_details_panel_lists_and_adds_what_is_required_in_the_same_year() -> void:
	var chart: NewsChart = _chart()
	var editor: NewsBookEditor = _show(chart, _same_year_example())
	chart.show_all_matches()
	await wait_process_frames(2)
	chart.choose_item(&"t")
	chart.box_for(&"t").selected = true
	var details: NewsDetailsPanel = chart.get_node("%DetailsPanel")
	assert_true(details.shown_fields().has("Requires Same Year"))
	var adder: OptionButton = details.control_for(SameYearRules.FIELD).find_child("AddSameYear", true, false) as OptionButton
	var offered: PackedStringArray = []
	for index: int in range(1, adder.item_count):
		offered.append(adder.get_item_text(index))
	assert_eq(offered, PackedStringArray(["c", "d", "m"]), "only the kinds drawn before chatter")
	adder.select(1)
	adder.item_selected.emit(1)
	assert_eq(SameYearRules.leaders_of(editor.find(&"t")), [&"c"] as Array[StringName])
	assert_eq(details.shown_fields()["Requires Same Year"], "c")
	var remove: Button = details.control_for(SameYearRules.FIELD).find_child("RemoveSameYear_c", true, false) as Button
	remove.pressed.emit()
	assert_eq(SameYearRules.leaders_of(editor.find(&"t")), [] as Array[StringName])


func test_removing_from_the_tree_cuts_same_year_arrows_too() -> void:
	_room_for_a_dialog()
	var chart: NewsChart = _chart()
	var editor: NewsBookEditor = _show(chart, _same_year_example())
	chart.link_same_year(&"m", &"c")
	chart.link_same_year(&"c", &"t")
	chart.show_all_matches()
	await wait_process_frames(2)
	chart.remove_from_tree(&"c")
	_confirm(chart).confirmed.emit()
	assert_eq(SameYearRules.leaders_of(editor.find(&"c")), [] as Array[StringName])
	assert_eq(SameYearRules.leaders_of(editor.find(&"t")), [] as Array[StringName])
	assert_null(chart.box_for(&"c"))


func test_arrange_puts_a_same_year_follower_beside_its_leader() -> void:
	var market: MarketNews = MarketNews.new()
	market.id = &"m"
	var follower: CompanyNews = CompanyNews.new()
	follower.id = &"c"
	follower.requires_same_year = [&"m"]
	var beside: NpcChatter = NpcChatter.new()
	beside.id = &"t"
	beside.requires_same_year = [&"c"]
	var next_year: NpcChatter = NpcChatter.new()
	next_year.id = &"u"
	next_year.requires = [&"c"]
	var lines: Array[Resource] = [market, follower, beside, next_year]
	var ids: Array[StringName] = [&"m", &"c", &"t", &"u"]
	var sizes: Dictionary[StringName, Vector2] = {}
	for id: StringName in ids:
		sizes[id] = Vector2(240, 100)
	var graph: NewsGraph = NewsGraph.from_lines(lines)
	var at: Dictionary[StringName, Vector2] = NewsLayout.positions(graph, ids, sizes)
	var gap: float = NewsLayout.COLUMN_GAP
	assert_eq(NewsLayout.rows(graph, ids), [[&"c", &"m", &"t"], [&"u"]] as Array[Array], "the same year is the same row")
	assert_eq(at[&"c"], at[&"m"] + Vector2(240 + gap, 0), "c to the right of m")
	assert_eq(at[&"t"], at[&"c"] + Vector2(240 + gap, 0), "t to the right of c")
	assert_eq(at[&"u"].y, 100 + NewsLayout.ROW_GAP, "u a row down")
	assert_eq(at[&"m"].x, -(3 * 240 + 2 * gap) / 2.0, "the three side by side, centered")


# --------------------------------------------- movement conditions (D302)


func _conditions_of(editor: NewsBookEditor, id: StringName) -> Array:
	return editor.find(id).get(&"move_conditions")


func test_the_details_panel_adds_edits_and_removes_a_movement_condition() -> void:
	var chart: NewsChart = _chart()
	var editor: NewsBookEditor = _show(chart, _example())
	chart.box_for(&"a").selected = true
	var details: NewsDetailsPanel = chart.get_node("%DetailsPanel")
	var box: VBoxContainer = details.control_for(&"move_conditions") as VBoxContainer
	assert_not_null(box, "Needs has its own list")
	(box.get_node("AddCondition") as Button).pressed.emit()
	var added: Array = _conditions_of(editor, &"a")
	assert_eq(added.size(), 1)
	assert_eq((added[0] as MoveCondition).target, MoveCondition.Target.ITS_SUBJECT, "a new one asks about its own subject")

	# Every change redraws the panel, so each control is found again.
	box = details.control_for(&"move_conditions") as VBoxContainer
	var up: CheckBox = box.get_node("Condition0/Moves/Up") as CheckBox
	up.button_pressed = true
	assert_eq((_conditions_of(editor, &"a")[0] as MoveCondition).moves, NewsBands.bit(NewsBands.Move.UP))
	box = details.control_for(&"move_conditions") as VBoxContainer
	var target: OptionButton = box.get_node("Condition0/Target") as OptionButton
	var energy: int = (target.get_meta(&"values") as Array).find(&"industry:energy")
	target.select(energy)
	target.item_selected.emit(energy)
	var edited: MoveCondition = _conditions_of(editor, &"a")[0]
	assert_eq(edited.target, MoveCondition.Target.INDUSTRY)
	assert_eq(edited.target_id, &"energy")
	assert_eq(edited.moves, NewsBands.bit(NewsBands.Move.UP), "the move stays ticked")
	assert_string_contains(chart.box_for(&"a").conditions_text(), "Needs: energy: Up")

	assert_true(chart.undo(), "each change is one undo")
	var undone: MoveCondition = _conditions_of(editor, &"a")[0]
	assert_eq(undone.target, MoveCondition.Target.ITS_SUBJECT, "the target change is taken back")
	assert_eq(undone.moves, NewsBands.bit(NewsBands.Move.UP))

	box = details.control_for(&"move_conditions") as VBoxContainer
	(box.get_node("Condition0/Remove") as Button).pressed.emit()
	assert_true(_conditions_of(editor, &"a").is_empty())


# ------------------------------------- a new box is brought into view (D303)


## A chart with room to show a chain: GUT's own window is tiny when headless.
func _roomy_chart() -> NewsChart:
	_room_for_a_dialog()
	var chart: NewsChart = _chart()
	chart.set_anchors_preset(Control.PRESET_TOP_LEFT)
	chart.size = Vector2(1600, 1000)
	return chart


## Scrolls the chart far from every box.
func _look_away(chart: NewsChart) -> void:
	var graph: GraphEdit = chart.get_node("%Chart") as GraphEdit
	graph.scroll_offset = Vector2(20000, 20000)


func test_an_item_opened_from_the_list_is_scrolled_into_view() -> void:
	var chart: NewsChart = _roomy_chart()
	_show(chart, _example())
	await wait_process_frames(3)
	_look_away(chart)
	assert_false(chart.is_in_view(&"a"), "the view is somewhere else")
	chart.choose_item(&"g")
	await wait_process_frames(3)
	assert_true(chart.is_in_view(&"g"), "the chosen item's box is in view")


func test_a_requirement_put_on_the_chart_is_scrolled_into_view() -> void:
	var chart: NewsChart = _roomy_chart()
	_show(chart, _example())
	await wait_process_frames(3)
	chart.box_for(&"c").selected = true
	_look_away(chart)
	var details: NewsDetailsPanel = chart.get_node("%DetailsPanel")
	details.requirement_added.emit(&"g")
	await wait_process_frames(3)
	assert_true(chart.is_in_view(&"g"), "the box put beside the rest is in view")


func test_a_box_already_in_view_does_not_move_the_view() -> void:
	var chart: NewsChart = _roomy_chart()
	_show(chart, _example())
	await wait_process_frames(3)
	var graph: GraphEdit = chart.get_node("%Chart") as GraphEdit
	chart.box_for(&"a").position_offset = Vector2(100, 100)
	graph.scroll_offset = Vector2.ZERO
	assert_true(chart.is_in_view(&"a"))
	chart.bring_into_view(&"a")
	assert_eq(graph.scroll_offset, Vector2.ZERO)


func test_a_chain_arranged_partly_off_the_left_edge_still_shows_its_chosen_box() -> void:
	# Arrange centers a tree on its root, so a wide chain starts left of the
	# view's edge: the box clicked in the list was half hidden.
	var chart: NewsChart = _roomy_chart()
	_show(chart, _example())
	chart.choose_item(&"a")
	await wait_process_frames(3)
	assert_true(chart.is_in_view(&"a"))
