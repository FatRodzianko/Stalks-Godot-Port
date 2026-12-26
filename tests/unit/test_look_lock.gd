extends GutTest
## The look lock: the interface's look, written down, so it cannot change by
## accident (decisions.md D390).
##
## **Why it exists.** The interface was standardized in D371 to D382. After
## that, small requests ("move this text to a new line") still came back with
## things nobody asked for: a section header in a different color, a table a
## few pixels wider. Nothing failed, because no test knew what the screen was
## supposed to look like. This one does.
##
## **What it does.** It opens every StalkleHeads tab, every side panel page,
## the NEWS panel and the base game's board on the real playing screen, and
## for every control on show writes three kinds of line:
##
## - `S`: its place in the tree, its class and its Theme style
##   (`theme_type_variation`). A header given another style changes this.
## - `G`: where it starts, how wide and how tall it is. A column that moved, a
##   panel that grew or text that wrapped onto another line changes this.
## - `T`: for headings and buttons, the words and the color they are drawn in.
##   A recolored heading changes this, however it was recolored.
##
## It does that for **two different matches** and keeps only the lines both
## produce. What a match's own figures decide (a long company name, a large
## price) differs between the two and drops out. What is left is the look.
## That is compared with the record in `tests/fixtures/look_lock.txt`.
##
## **The news, the companies and the traders are a fixed copy** (D402, D404),
## in `tests/fixtures/look_lock_content/`. Dropping what differs was not
## enough: a headline with a body in both matches is recorded, one more line
## in a pool changes which headline each match draws, and both matches open
## the same company, so its description's length is recorded too. So the lock
## reads its own copy, and writing news, a description or a trader's chatter
## cannot fail it. A change to how news is chosen still can. If the copy
## stops loading (an industry renamed, a field added), refresh it with
## `tools/look_lock_content_snapshot.gd`, then rewrite the record.
##
## **If it fails, the look changed.** The message lists what is gone (`-`) and
## what is new (`+`), by view.
##
##   1. If you did not mean to change that, your change broke it. Undo that
##      part. Do not update the record.
##   2. If the change is what was asked for, update the record and commit it
##      with the change. In PowerShell, from the project root:
##
##          $env:LOOK_LOCK_UPDATE = "1"
##          & <godot> --headless --path . -s res://addons/gut/gut_cmdln.gd -gselect=test_look_lock
##          Remove-Item Env:LOOK_LOCK_UPDATE
##
##      Then read the diff of `look_lock.txt`. Every line in it should be
##      something the request named. A line that is not is a fault in the
##      change, not in the record.
##
## **What it does not see:** anything not on these views (the title screen, the
## lobby, the dialogs), the vertical place of things, and colors of anything
## but headings and buttons.


const ScreenScene: PackedScene = preload("res://src/ui/screens/gameplay/gameplay_screen.tscn")

const RECORD_PATH: String = "res://tests/fixtures/look_lock.txt"

## The lock's own copy of the news, the company profiles and the desk traders
## (D402, D404), made by tools/look_lock_content_snapshot.gd. What is written
## to src/data/ does not reach it.
const NEWS_PATH: String = "res://tests/fixtures/look_lock_content/news"
const COMPANIES_PATH: String = "res://tests/fixtures/look_lock_content/companies"
const TRADERS_PATH: String = "res://tests/fixtures/look_lock_content/traders"

## The retired-ids list is not read: an id retired later would make the fixed
## copy fail to load, though nothing about the look changed.
const NO_RETIRED_IDS: String = ""

## Where a failing run leaves what it saw, to compare with the record by hand.
const SEEN_PATH: String = "user://look_lock_seen.txt"

## Set to "1" to rewrite the record instead of checking it.
const UPDATE_VARIABLE: String = "LOOK_LOCK_UPDATE"

const PICTURE: Vector2 = Vector2(640, 360)

## The two matches. They differ in seed and in length, so they differ in every
## figure and every line of news.
const MATCHES: Array[Vector2i] = [Vector2i(20261211, 6), Vector2i(777, 4)]

## The most differences a failure prints.
const MOST_SHOWN: int = 40

var _screen: GameplayScreen
var _session: LocalSession
var _saved_user: UserSettings


func before_each() -> void:
	_saved_user = UserSettings.load_from()
	var known: UserSettings = UserSettings.new()
	known.save_to()


func after_each() -> void:
	_saved_user.save_to()


func test_the_look_is_as_recorded() -> void:
	var first: Dictionary[String, PackedStringArray] = await _look_of(MATCHES[0])
	var second: Dictionary[String, PackedStringArray] = await _look_of(MATCHES[1])
	var seen: PackedStringArray = []
	for view: String in first:
		seen.append("== %s" % view)
		for line: String in first[view]:
			if second[view].has(line):
				seen.append(line)
	assert_gt(seen.size(), 300, "the views were opened and read")

	if OS.get_environment(UPDATE_VARIABLE) == "1":
		_write(RECORD_PATH, seen)
		pass_test("the record was rewritten: %d lines" % seen.size())
		return

	_write(SEEN_PATH, seen)
	var recorded: PackedStringArray = _read(RECORD_PATH)
	var differences: PackedStringArray = _differences(recorded, seen)
	var shown: PackedStringArray = differences.slice(0, MOST_SHOWN)
	assert_eq(
		differences.size(),
		0,
		"the look changed (- recorded, + now; %d differences, this run is in %s):\n%s" % [
			differences.size(), ProjectSettings.globalize_path(SEEN_PATH), "\n".join(shown),
		],
	)


# ----------------------------------------------------------------- the views

## Every view of one match, by name: the lines of each, sorted, each once.
func _look_of(game: Vector2i) -> Dictionary[String, PackedStringArray]:
	var looks: Dictionary[String, PackedStringArray] = {}
	_start(GameMode.Value.STALKLEHEADS, game.x, game.y)
	var companies: Array[CompanyState] = _session.state().market.companies
	_session.request_buy(&"p0", companies[0].id, 5)
	_session.request_buy(&"p0", companies[7].id, 12)
	var tabs: MarketTabs = _screen.market_tabs()

	looks["exchange, holdings"] = await _lines()
	tabs.side_button(SidePanel.Page.RANKINGS).pressed.emit()
	looks["exchange, rankings"] = await _lines()
	tabs.side_button(SidePanel.Page.DESK).pressed.emit()
	looks["exchange, desk"] = await _lines()
	tabs.side_button(SidePanel.Page.DESK).pressed.emit()

	tabs.select_tab(MarketTabs.Tab.MARKET)
	looks["market"] = await _lines()
	tabs.select_tab(MarketTabs.Tab.INDUSTRIES)
	looks["industries"] = await _lines()
	tabs.show_company(companies[0].id)
	looks["company"] = await _lines()
	tabs.select_tab(MarketTabs.Tab.PERFORMANCE)
	looks["performance"] = await _lines()
	tabs.performance_tab().by_industry_button().pressed.emit()
	looks["performance, by industry"] = await _lines()
	tabs.select_tab(MarketTabs.Tab.MESSAGES)
	looks["messages"] = await _lines()
	tabs.select_tab(MarketTabs.Tab.MUSIC)
	looks["music"] = await _lines()

	tabs.select_tab(MarketTabs.Tab.EXCHANGE)
	_screen.get_node("%EventFlavour").more_requested.emit()
	looks["news"] = await _lines()
	_end()

	_start(GameMode.Value.BASE, game.x, game.y)
	_session.request_buy(&"p0", _session.state().stalks[1].id, 5)
	looks["base game"] = await _lines()
	_end()
	return looks


func _start(mode: GameMode.Value, rng_seed: int, years: int) -> void:
	var settings: GameSettings = GameSettings.new()
	settings.mode = mode
	settings.max_years = 20
	settings.player_count = 1
	settings.loans_enabled = true
	settings.rng_seed = rng_seed
	_session = LocalSession.create(settings, _library(mode))
	_screen = ScreenScene.instantiate()
	_screen.setup(_session)
	add_child(_screen)
	add_child(_session)
	_screen.size = PICTURE
	for _year: int in years:
		_session.set_ready(&"p0", true)
	if _screen.news_panel() != null:
		_screen.news_panel().close()


## The match's content as the game loads it (`MatchSetup.load_library`),
## except that the news, the companies and the traders come from the lock's
## fixed copy.
func _library(mode: GameMode.Value) -> ContentLibrary:
	var library: ContentLibrary = ContentLibrary.load_from()
	if mode == GameMode.Value.STALKLEHEADS:
		library.load_fundamentals(
			COMPANIES_PATH,
			ContentLibrary.INDUSTRIES_DIR,
			TRADERS_PATH,
			ContentLibrary.SHORT_SQUEEZE_PATH,
			NEWS_PATH,
			NO_RETIRED_IDS,
		)
	assert_true(
		library.is_valid(),
		"the lock's copy of the content no longer loads; refresh it with tools/look_lock_content_snapshot.gd: %s" % [
			"; ".join(library.errors),
		],
	)
	return library


func _end() -> void:
	_screen.free()
	_session.free()


# ------------------------------------------------------------------ the lines

## The screen as it stands, once layout has settled.
func _lines() -> PackedStringArray:
	await wait_physics_frames(4)
	var found: Dictionary[String, bool] = {}
	_read_control(_screen, "", found)
	var lines: PackedStringArray = PackedStringArray(found.keys())
	lines.sort()
	return lines


func _read_control(node: Node, under: String, found: Dictionary[String, bool]) -> void:
	var path: String = under
	var control: Control = node as Control
	if control != null:
		if not control.is_visible_in_tree():
			return
		path = "%s/%s" % [under, _name_of(control)]
		var kind: String = _class_of(control)
		found["S %s | %s | %s" % [path, kind, control.theme_type_variation]] = true
		var rect: Rect2 = control.get_global_rect()
		found["G %s | x %d w %d h %d" % [path, rect.position.x, rect.size.x, rect.size.y]] = true
		var words: String = _words_of(control)
		if not words.is_empty():
			found["T %s | %s" % [path, words]] = true
	for child: Node in node.get_children():
		_read_control(child, path, found)


## A node made in code has a name Godot gave it, with a number that depends on
## how many were made before it. Its class stands in for that.
func _name_of(control: Control) -> String:
	var given: String = String(control.name)
	if given.contains("@"):
		return _class_of(control)
	return given


func _class_of(control: Control) -> String:
	var script: Script = control.get_script() as Script
	if script != null and not String(script.get_global_name()).is_empty():
		return String(script.get_global_name())
	return control.get_class()


## A heading's or a button's words and the color they are drawn in.
func _words_of(control: Control) -> String:
	var label: Label = control as Label
	if label != null and String(label.theme_type_variation).contains("Head"):
		return "\"%s\" #%s" % [label.text, label.get_theme_color(&"font_color").to_html(false)]
	var button: Button = control as Button
	if button != null:
		return "\"%s\" #%s" % [button.text, button.get_theme_color(&"font_color").to_html(false)]
	return ""


# ----------------------------------------------------------------- the record

func _write(path: String, lines: PackedStringArray) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string("\n".join(lines) + "\n")
	file.close()


func _read(path: String) -> PackedStringArray:
	if not FileAccess.file_exists(path):
		return PackedStringArray()
	var text: String = FileAccess.get_file_as_string(path).replace("\r\n", "\n")
	return text.strip_edges().split("\n")


## What is in one list and not the other, each under its view's name.
func _differences(recorded: PackedStringArray, seen: PackedStringArray) -> PackedStringArray:
	var was: Dictionary[String, bool] = _by_view(recorded)
	var now: Dictionary[String, bool] = _by_view(seen)
	var found: Array[String] = []
	for line: String in was:
		if not now.has(line):
			found.append("- %s" % line)
	for line: String in now:
		if not was.has(line):
			found.append("+ %s" % line)
	found.sort_custom(_by_text_after_the_sign)
	return PackedStringArray(found)


func _by_text_after_the_sign(first: String, second: String) -> bool:
	return first.substr(2) < second.substr(2)


## Each line with its view's name in front, so the same line on two views is
## two lines.
func _by_view(lines: PackedStringArray) -> Dictionary[String, bool]:
	var keyed: Dictionary[String, bool] = {}
	var view: String = ""
	for line: String in lines:
		if line.begins_with("== "):
			view = line.substr(3)
			continue
		keyed["[%s] %s" % [view, line]] = true
	return keyed
