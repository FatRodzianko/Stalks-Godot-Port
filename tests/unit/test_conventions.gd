extends GutTest
## Readability rules, enforced by a machine instead of by memory.
##
## **Why this file exists.** This project has two kinds of rule. Static typing
## is enforced in `project.godot` (`untyped_declaration=2` makes untyped code a
## hard parse error) and has never once drifted. The naming and readability
## rules in `CLAUDE.md` were enforced by nothing, and drifted badly — eighteen
## signal connections were written in a style the same document forbids, over
## weeks, without anybody noticing.
##
## Same project, same author, opposite outcomes. The difference was purely
## whether a machine checked. So the rules that matter now get checked.
##
## These scan the source as text. That is crude, and it is the point: a crude
## check that runs every time beats a precise rule nobody runs.
##
## **If one of these fails**, the fix is almost always to give the thing a name.
## Do not add an exception without reading `CLAUDE.md` and deciding the rule
## itself is wrong.


## Where the game's own code lives. `addons/` is third-party and `tools/` is
## developer scripts; neither is ours to style.
const SOURCE_DIR: String = "res://src"

## The one addon that is ours, the News Flow Chart (docs/news-flow-chart.md),
## held to the same rules as `src/`.
const OWN_ADDON_DIR: String = "res://addons/news_flow_chart"

## The documentation, which is a release gate in this project and so is held to
## the placeholder rule as well. See `test_no_document_has_a_leftover_placeholder`.
const DOCS_DIR: String = "res://docs"

## The simulation, which must not depend on a node (CLAUDE.md, "Architecture").
const SIM_DIR: String = "res://src/sim"

## The interface, and the scenes that are tables: the StalkleHeads tabs and the
## row scenes of the table kit (decisions.md D371).
const UI_DIR: String = "res://src/ui"
const TABLE_SCENE_DIR: String = "res://src/ui/screens/stalkleheads"
const TABLE_ROW_SCENES: PackedStringArray = [
	"res://src/ui/widgets/cell_row.tscn",
	"res://src/ui/widgets/company_row.tscn",
	"res://src/ui/widgets/music_track_row.tscn",
	"res://src/ui/widgets/side_holding_row.tscn",
	"res://src/ui/widgets/side_ranking_row.tscn",
]

## The widgets only StalkleHeads uses, besides the row scenes above. With the
## scripts in `TABLE_SCENE_DIR` and the row scenes' own scripts, these are the
## files the script half of the Theme rule covers (decisions.md D380). The
## base game's scripts keep the overrides they have: they are out of scope by
## folder, not excused line by line.
const STALKLEHEADS_WIDGET_SCRIPTS: PackedStringArray = [
	"res://src/ui/widgets/chart_widget.gd",
	"res://src/ui/widgets/margin_sale_panel.gd",
	"res://src/ui/widgets/trade_box.gd",
	"res://src/ui/widgets/trade_line.gd",
	"res://src/ui/widgets/whisper_row.gd",
	"res://src/ui/widgets/wipe_out_panel.gd",
	"res://src/ui/widgets/wipe_out_row.gd",
	"res://src/ui/widgets/year_digest_panel.gd",
]

## The only files that may read the fund's stored level (D410, D411).
const FUND_LEVEL_KEEPERS: PackedStringArray = [
	"res://src/sim/earnings_market.gd",
	"res://src/sim/earnings_year_resolver.gd",
	"res://src/sim/earnings_year_result.gd",
	"res://src/sim/market_readouts.gd",
	"res://src/net/market_sync.gd",
]

## Every substitution marker a script has ever left behind, shared by the
## source and docs scans so neither can know one the other does not. In docs,
## an all-letter marker counts only when no letter touches it, so a longer
## capitalized word that happens to contain one is left alone.
const PLACEHOLDER_MARKERS: PackedStringArray = ["DASH", "ARROW", "{WARN}", "@@"]

var _node_use: RegEx = RegEx.create_from_string(
	"^extends (Node|Control|CanvasItem)\\b|get_node|get_tree\\(|get_parent\\(|\\$[A-Za-z%\"]|\\bAudio\\."
)
var _global_random: RegEx = RegEx.create_from_string(
	"(^|[^.\\w])(randi|randf|randi_range|randf_range|randfn|randomize)\\(|\\.shuffle\\(\\)|\\.pick_random\\(\\)"
)
var _rpc_with_modes: RegEx = RegEx.create_from_string(
	"^@rpc\\(\"(authority|any_peer)\", \"(call_remote|call_local)\", \"(reliable|unreliable|unreliable_ordered)\"(, \\d+)?\\)"
)
var _fund_level_read: RegEx = RegEx.create_from_string("\\b(fund_level|fund_level_after|index_level|index_level_after)\\b")
var _print_call: RegEx = RegEx.create_from_string("\\bprint(s|t|_rich|err|raw|_debug)?\\(")
var _doc_placeholder: RegEx = RegEx.create_from_string(_doc_placeholder_pattern())
var _typed_sort_mark: RegEx = RegEx.create_from_string("\"\\s?[v^]\"")
var _script_theme_override: RegEx = RegEx.create_from_string(
	"add_theme_(stylebox|font|font_size|icon)_override\\(|add_theme_constant_override\\([^,]+,\\s*-?\\d+(\\.\\d+)?\\s*\\)"
)
var _minimum_size_set: RegEx = RegEx.create_from_string("custom_minimum_size(\\.[xy])?\\s*=(?!=)\\s*([^#]*)")
var _nonzero_number: RegEx = RegEx.create_from_string("(?<![\\w.]|, -)\\d*[1-9]\\d*(\\.\\d+)?")


func _gd_files(dir_path: String) -> PackedStringArray:
	return _files_under(dir_path, ".gd")


func _files_under(dir_path: String, suffix: String) -> PackedStringArray:
	var found: PackedStringArray = []
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return found

	dir.list_dir_begin()
	var name: String = dir.get_next()
	while not name.is_empty():
		var full: String = "%s/%s" % [dir_path, name]
		if dir.current_is_dir():
			found.append_array(_files_under(full, suffix))
		elif name.ends_with(suffix):
			found.append(full)
		name = dir.get_next()
	dir.list_dir_end()
	return found


func _lines_of(path: String) -> PackedStringArray:
	return FileAccess.get_file_as_string(path).split("\n")


## Every offending `file:line  text`, so a failure says exactly where to look
## rather than just that something is wrong somewhere.
func _offenders(matcher: Callable) -> PackedStringArray:
	return _offenders_in(_our_gd_files(), matcher)


## Every script of ours: `src/` and our own addon.
func _our_gd_files() -> PackedStringArray:
	var files: PackedStringArray = _gd_files(SOURCE_DIR)
	files.append_array(_gd_files(OWN_ADDON_DIR))
	return files


## Every scene that is a table or a line of one.
func _table_scenes() -> PackedStringArray:
	var scenes: PackedStringArray = _files_under(TABLE_SCENE_DIR, ".tscn")
	scenes.append_array(TABLE_ROW_SCENES)
	return scenes


## Every script that draws a StalkleHeads table or a part of one.
func _stalkleheads_scripts() -> PackedStringArray:
	var scripts: PackedStringArray = _gd_files(TABLE_SCENE_DIR)
	for scene: String in TABLE_ROW_SCENES:
		scripts.append(scene.trim_suffix(".tscn") + ".gd")
	scripts.append_array(STALKLEHEADS_WIDGET_SCRIPTS)
	return scripts


func _offenders_in(paths: PackedStringArray, matcher: Callable) -> PackedStringArray:
	var found: PackedStringArray = []
	for path: String in paths:
		var lines: PackedStringArray = _lines_of(path)
		for index: int in lines.size():
			var line: String = lines[index]
			if matcher.call(line):
				found.append("%s:%d  %s" % [path, index + 1, line.strip_edges()])
	return found


# --------------------------------------------------------------- the rules
#
# Each rule is a named predicate below the tests, `_is_...(line) -> bool`, so
# `test_every_rule_flags_its_bad_sample_and_passes_its_good_one` can feed it a
# line that breaks the rule and one that does not. A predicate that can never
# match passes on any source at all; that is how the split-conditional rule
# missed five two-line splits (docs/test-audit.md FC1, FC2, decisions.md D322).

func test_no_inline_function_is_connected_to_a_signal() -> void:
	# `connect(func() -> void: thing.emit(x))` is the style that prompted this
	# file. It reads as nonsense to anyone who has not met a lambda, it buries
	# behaviour inside wiring, and it cannot be found by searching for a name.
	# Give it a name: `connect(_on_kick_button_pressed)`.
	var offenders: PackedStringArray = _offenders(_is_inline_connect)
	assert_eq(offenders, PackedStringArray(), "inline functions connected to signals")


func test_no_signal_is_connected_straight_to_another_signals_emit() -> void:
	# `connect(play_requested.emit)` works, but passing one signal's `emit` as
	# a callable is a Godot idiom rather than something readable. A named
	# method that emits is one more line and says what it is for.
	var offenders: PackedStringArray = _offenders(_is_emit_connect)
	assert_eq(offenders, PackedStringArray(), "signals connected to another signal's emit")


func test_every_connection_target_has_a_name() -> void:
	# The general form of both rules above: whatever is connected must be
	# something a reader can go and look up.
	var offenders: PackedStringArray = _offenders(_is_unnamed_connect)
	assert_eq(offenders, PackedStringArray(), "connections to something unnamed")


func test_every_tooltip_is_wrapped_to_the_house_width() -> void:
	# Godot draws a tooltip one line per newline, so a long one runs across
	# the screen and is pushed against its far edge, away from the pointer.
	# Every tooltip goes through `TermTips.fit`, which wraps at `MAX_CHARS`
	# (D184). The year-by-year list missed it and its long years ran off the
	# screen, found in play on 2026-12-03 (D309). A short literal needs no
	# wrapping and is allowed as it is.
	var offenders: PackedStringArray = _offenders(_is_unwrapped_tooltip)
	assert_eq(offenders, PackedStringArray(), "tooltips not wrapped by TermTips.fit")


func test_no_conditional_expression_is_split_across_lines() -> void:
	# GDScript allows `value_if_true if condition else value_if_false`, and on
	# one short line it reads fine. Split across lines it puts the condition
	# after the answer, which is backwards for anyone reading top to bottom.
	# An if/else block says the same thing in the order a person thinks it.
	var offenders: PackedStringArray = _offenders(_is_split_conditional)
	assert_eq(offenders, PackedStringArray(), "conditional expressions split over lines")


func test_money_is_dollars_not_coins() -> void:
	# The game shows money with a dollar sign. "Coins" was a word the code's
	# comments used for a whole unit of it, and it reached three tooltips
	# before the owner noticed. Money is dollars, in comments too, so the
	# word cannot leak again (decisions.md D388).
	var offenders: PackedStringArray = _offenders(_names_money_as_coins)
	assert_eq(offenders, PackedStringArray(), "money called coins: say dollars")


func test_no_exported_packed_array_defaults_to_an_array_literal() -> void:
	# `@export var words: PackedStringArray = []` works in the game, but the
	# editor shows the field as empty: the Inspector never shows what the
	# `.tres` file holds, and saving the file from the editor writes the empty
	# list back over it. Seen in Godot 4.7.2 on scripts without `@tool`, which
	# the editor does not run. Write `= PackedStringArray()` (or the matching
	# Packed type) and the editor shows the file's values. Typed
	# `Array[...] = []` exports are not affected. Found when
	# src/data/chat/keywords.tres showed no words (decisions.md D257).
	var offenders: PackedStringArray = _offenders(_is_packed_export_with_literal)
	assert_eq(offenders, PackedStringArray(), "exported Packed arrays defaulting to []")


func test_no_source_file_has_a_leftover_placeholder() -> void:
	# A substitution that did not happen. Thirteen literal "DASH" markers once
	# shipped in doc comments this way, and later five "@@" ones: a second
	# placeholder, used by the same kind of script, that this check did not
	# know to look for. Add the marker to PLACEHOLDER_MARKERS the moment you
	# invent it.
	var offenders: PackedStringArray = _offenders(_is_source_placeholder)
	assert_eq(offenders, PackedStringArray(), "unsubstituted placeholders")


func test_no_source_file_has_a_debugging_trace_left_in() -> void:
	# `print()` in shipped code is either a leftover trace or output that
	# belongs on screen. Tools and tests print freely; `src/` should not.
	#
	# **One exemption, kept deliberately narrow.** Host migration happens on
	# another machine in the seconds after a host walks out, and every way it
	# fails looks like something else failing - a board that stops updating, a
	# player who cannot connect, a game that carries on single-handed. Three
	# faults were diagnosed by guesswork before it had a log. Those lines are
	# tagged `MIGRATION_LOG` and go to the log file (development.md S10);
	# nothing else may take this exit. See decisions.md D108a.
	var offenders: PackedStringArray = _offenders(_is_stray_print)
	assert_eq(offenders, PackedStringArray(), "stray print statements")


## CLAUDE.md, "Separate the simulation from the scene tree": `src/sim` has no
## node dependencies, so the economy runs in a test with no window, scene or
## peer. No node base class, no tree lookups, no autoload.
func test_the_simulation_touches_no_node() -> void:
	var files: PackedStringArray = _gd_files(SIM_DIR)
	assert_gt(files.size(), 20, "expected to find the simulation's scripts")
	var offenders: PackedStringArray = _offenders_in(files, _is_node_use)
	assert_eq(offenders, PackedStringArray(), "node dependencies in the simulation")


## CLAUDE.md, "Money and Determinism": every random draw goes through an
## injected `RandomNumberGenerator`, so a match replays from its seed. The
## global functions, `shuffle()` and `pick_random()` all use Godot's own
## generator, which nothing seeds.
func test_no_code_uses_the_global_random_generator() -> void:
	var offenders: PackedStringArray = _offenders(_is_global_random)
	assert_eq(offenders, PackedStringArray(), "draws from the global random generator")


## Decisions D410 and D411: the fund's stored level is the fund's price and
## halves when the fund splits, so it is not the market index. Only the files
## that keep it read it; everything else asks `MarketReadouts`, where
## `market_index_levels` is the index that never splits.
func test_only_its_keepers_read_the_funds_stored_level() -> void:
	var files: PackedStringArray = []
	for path: String in _our_gd_files():
		if not FUND_LEVEL_KEEPERS.has(path):
			files.append(path)
	assert_gt(files.size(), 100, "expected to find the source")
	var offenders: PackedStringArray = _offenders_in(files, _is_fund_level_read)
	assert_eq(offenders, PackedStringArray(), "the fund's stored level read outside its keepers; use MarketReadouts")


## CLAUDE.md, "Multiplayer": every `@rpc` states who may call it, where it
## runs and how it travels, rather than leaning on Godot's defaults.
func test_every_rpc_states_its_modes() -> void:
	var offenders: PackedStringArray = _offenders(_is_rpc_without_modes)
	assert_eq(offenders, PackedStringArray(), "@rpc without all three modes")


## CLAUDE.md, "Autoloads": a global service is reached by its singleton name,
## never by a path from the root, which breaks when the tree changes.
func test_no_code_reaches_a_node_from_the_root() -> void:
	var offenders: PackedStringArray = _offenders(_is_root_path)
	assert_eq(offenders, PackedStringArray(), "node paths from /root")


## Every predicate above flags a line that breaks its rule and passes one that
## keeps it. Without this, a predicate that can never match leaves its rule
## green whatever the source says (docs/test-audit.md FC2).
func test_no_table_scene_overrides_the_theme() -> void:
	# The table kit (decisions.md D371): a table's look is a Theme type
	# variation, so one change in the Theme reaches every table. An override
	# written on a node in a scene file is a table that will not follow. This
	# covers the StalkleHeads tabs and the row scenes the kit is made of.
	var offenders: PackedStringArray = _offenders_in(_table_scenes(), _is_scene_theme_override)
	assert_eq(offenders, PackedStringArray(), "theme overrides in a table scene")


func test_no_stalkleheads_script_overrides_the_theme() -> void:
	# The script half of the rule above (decisions.md D380). A stylebox, font,
	# font size or icon set on a node from code is a look the Theme does not
	# hold; so is a spacing written as a number. Two things stay allowed: a
	# color picked by a rule (green for a gain), and a spacing worked out while
	# the game runs, such as a heading inset by its list's scroll bar.
	var offenders: PackedStringArray = _offenders_in(_stalkleheads_scripts(), _is_script_theme_override)
	assert_eq(offenders, PackedStringArray(), "theme overrides in a StalkleHeads script")


func test_no_minimum_size_is_a_bare_pixel_count() -> void:
	# A width set from code is a count of characters times the cell width, or
	# a named constant, or a measurement (D380). A bare number is a width
	# nobody can find again when the table changes. Zero, which only clears a
	# size, is allowed.
	var offenders: PackedStringArray = _offenders_in(_gd_files(UI_DIR), _is_pixel_minimum_size)
	assert_eq(offenders, PackedStringArray(), "minimum sizes written as bare pixel counts")


func test_no_row_is_built_by_hand() -> void:
	# A line of a table is a `CellRow`, or one of the row scenes (D371, D380).
	# An `HBoxContainer` made in code and filled with labels is a row that
	# shares nothing with the others, which is how the tables drifted apart.
	var offenders: PackedStringArray = _offenders_in(_gd_files(UI_DIR), _is_hand_built_row)
	assert_eq(offenders, PackedStringArray(), "rows built in code outside the table kit")


func test_no_sort_mark_is_typed_as_a_character() -> void:
	# A sorted heading is marked by `SortMark`, the triangle sprite, the same
	# on every table (D371). The mark used to be a typed `^` or `v`, which is
	# how two tables came to mark a sort differently.
	var offenders: PackedStringArray = _offenders_in(_gd_files(UI_DIR), _is_typed_sort_mark)
	assert_eq(offenders, PackedStringArray(), "sort marks typed as characters")


func test_every_rule_flags_its_bad_sample_and_passes_its_good_one() -> void:
	var samples: Array[Array] = [
		# [predicate, a line it must flag, a line it must pass]
		[_is_inline_connect, "\tbutton.pressed.connect(func() -> void: go())", "\tbutton.pressed.connect(_on_button_pressed)"],
		[_is_emit_connect, "\tbutton.pressed.connect(play_requested.emit)", "\tbutton.pressed.connect(_on_button_pressed)"],
		[_is_unnamed_connect, "\tbutton.pressed.connect( func() -> void: go())", "\tbutton.pressed.connect(_on_button_pressed)"],
		[_is_unnamed_connect, "\tbutton.pressed.connect(", "\tbutton.pressed.connect(_on_button_pressed, CONNECT_ONE_SHOT)"],
		[_is_unwrapped_tooltip, "\tlabel.tooltip_text = long_text", "\tlabel.tooltip_text = TermTips.fit(long_text)"],
		[_is_unwrapped_tooltip, "\tlabel.tooltip_text = \"%s\"" % "x".repeat(TermTips.MAX_CHARS + 1), "\tlabel.tooltip_text = \"Short\""],
		[_is_split_conditional, "\t\tif x > 3", "\tif x > 3:"],
		[_is_split_conditional, "\t\telse \"down\"", "\telse:"],
		[_is_split_conditional, "\t\t\"up\" if x > 0 else", "\tvar a: int = 1 if x else 2"],
		[_is_packed_export_with_literal, "@export var words: PackedStringArray = []", "@export var words: PackedStringArray = PackedStringArray()"],
		[_is_source_placeholder, "## A DASH B", "## A - B"],
		[_is_source_placeholder, "## A @@ B", "## A - B"],
		[_is_doc_placeholder, "a mark (DASH), then", "a DASHBOARD, then"],
		[_is_doc_placeholder, "go ARROW there", "go to the ARROWHEAD"],
		[_is_doc_placeholder, "{WARN} read this", "read this"],
		[_is_stray_print, "\tprint(\"here\")", "\tprint(MIGRATION_LOG, \"promoted\")"],
		[_is_stray_print, "\tif x: printerr(\"here\")", "\tvar printed: int = 0"],
		[_is_stray_print, "\tprints(\"a\", \"b\")", "\tsprint(\"a\")"],
		[_is_node_use, "extends Node", "extends RefCounted"],
		[_is_node_use, "\tvar n: Node = get_node(\"Thing\")", "\tvar n: int = node_count"],
		[_is_node_use, "\tawait get_tree().process_frame", "\tvar tree: int = 0"],
		[_is_node_use, "\tAudio.play_click()", "\tvar audio: int = 0"],
		[_is_global_random, "\tvar roll: int = randi_range(1, 6)", "\tvar roll: int = rng.randi_range(1, 6)"],
		[_is_global_random, "\tvar roll: float = randf()", "\tvar roll: float = rng.randf()"],
		[_is_global_random, "\tdeck.shuffle()", "\tdeck.sort()"],
		[_is_global_random, "\tvar card: int = deck.pick_random()", "\tvar card: int = deck[rng.randi_range(0, 3)]"],
		[_is_rpc_without_modes, "@rpc(\"any_peer\")", "@rpc(\"any_peer\", \"call_remote\", \"reliable\")"],
		[_is_rpc_without_modes, "@rpc", "@rpc(\"authority\", \"call_local\", \"unreliable_ordered\", 2)"],
		[_is_scene_theme_override, "theme_override_constants/separation = 10", "theme_type_variation = &\"TableRow\""],
		[_is_script_theme_override, "\tline.add_theme_stylebox_override(\"normal\", box)", "\tline.theme_type_variation = &\"TableRow\""],
		[_is_script_theme_override, "\tlabel.add_theme_font_size_override(\"font_size\", 24)", "\tlabel.add_theme_color_override(\"font_color\", Palette.for_change(change))"],
		[_is_script_theme_override, "\tgrid.add_theme_constant_override(&\"h_separation\", 0)", "\tslot.add_theme_constant_override(\"margin_right\", int(bar.get_combined_minimum_size().x))"],
		[_is_pixel_minimum_size, "\tlabel.custom_minimum_size.x = 54", "\tlabel.custom_minimum_size.x = PRICE_CHARS * CellRow.CELL_WIDTH"],
		[_is_pixel_minimum_size, "\ticon.custom_minimum_size = Vector2(18, 13)", "\ticon.custom_minimum_size = Vector2(ICON_WIDTH, text_height)"],
		[_is_pixel_minimum_size, "\tline.custom_minimum_size.x = width + 4", "\tbutton.custom_minimum_size.x = 0.0"],
		[_is_pixel_minimum_size, "\tline.custom_minimum_size.y = 12  # one line", "\tif _strip.custom_minimum_size.x != width:"],
		[_is_pixel_minimum_size, "\tline.custom_minimum_size.x = 120.0", "\tsource.custom_minimum_size.x = font.get_string_size(WIDEST, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x"],
		[_is_hand_built_row, "\tvar row: HBoxContainer = HBoxContainer.new()", "\tvar row: CellRow = CellRowScene.instantiate()"],
		[_is_typed_sort_mark, "const SORT_UP: String = \"^\"", "	SortMark.show(label, 5, SortMark.Direction.UP)"],
		[_is_typed_sort_mark, "	caption += \" v\"", "	caption += \" \""],
		[_is_root_path, "\tvar audio: Node = get_node(\"/root/Audio\")", "\tAudio.play_click()"],
		[_is_fund_level_read, "\tvar index: float = state.market.fund_level", "\tvar index: Array[float] = MarketReadouts.market_index_levels(state)"],
		[_is_fund_level_read, "\tvar was: float = result.fund_level_after", "\tvar levels: Array[float] = MarketReadouts.fund_levels(state)"],
	]
	for sample: Array in samples:
		var rule: Callable = sample[0]
		var bad: String = sample[1]
		var good: String = sample[2]
		assert_true(rule.call(bad), "%s should flag: %s" % [rule.get_method(), bad])
		assert_false(rule.call(good), "%s should pass: %s" % [rule.get_method(), good])


## The same placeholder rule, applied to `docs/`.
##
## Documentation is a release gate here, not an afterthought: a successor with
## no access to anyone who worked on this has to be able to read it. A literal
## "DASH" in the middle of a sentence is a straightforward failure of that.
##
## **This check was added because it immediately found five.** The source was
## scanned for placeholders from the day that rule existed; `docs/` was not, and
## five had been sitting in `exporting.md`, `porting-plan.md` and
## `steam-integration.md` since the scripts that wrote them substituted a
## marker and never put the character back.
func test_no_document_has_a_leftover_placeholder() -> void:
	var offenders: PackedStringArray = _offenders_in(_files_under(DOCS_DIR, ".md"), _is_doc_placeholder)
	assert_eq(offenders, PackedStringArray(), "unsubstituted placeholders in docs")


## The table of contents at the top of `docs/manual-testing.md` (added
## 2026-12-01 at the owner's request): every lettered section, "### BD - ...",
## has an `<a id="section-bd"></a>` line just above it and a link in the
## table. A section added without either would be missing from the table, and
## nobody would notice until they went looking for it.
func test_every_manual_test_section_is_in_the_table_of_contents() -> void:
	var lines: PackedStringArray = _lines_of("res://docs/manual-testing.md")
	var text: String = "\n".join(lines)
	var heading: RegEx = RegEx.create_from_string("^### ([A-Z]{1,2}) - ")
	var missing: PackedStringArray = []
	var checked: int = 0
	for index: int in lines.size():
		var found: RegExMatch = heading.search(lines[index])
		if found == null:
			continue
		var key: String = found.get_string(1).to_lower()
		var tag: String = '<a id="section-%s"></a>' % key
		var tagged: bool = index >= 2 and lines[index - 2] == tag
		if not tagged or not text.contains("(#section-%s)" % key):
			missing.append(found.get_string(1))
		checked += 1
	assert_gt(checked, 40, "the scan found the lettered sections")
	assert_eq(missing, PackedStringArray(), "sections with no anchor or no link in the table of contents")


func test_the_scan_actually_reaches_the_source() -> void:
	# Guards every test above: a broken path would make them all pass by
	# scanning nothing at all, which is the classic way a lint quietly dies.
	var files: PackedStringArray = _gd_files(SOURCE_DIR)
	assert_gt(files.size(), 30, "expected to find the project's source files")
	assert_true(
		"%s/net/host_session.gd" % SOURCE_DIR in files,
		"a known file should be among those scanned",
	)
	assert_true(
		"%s/core/news_graph.gd" % OWN_ADDON_DIR in _our_gd_files(),
		"the News Flow Chart's scripts should be scanned too",
	)

	var scenes: PackedStringArray = _table_scenes()
	assert_gt(scenes.size(), 10, "expected to find the table scenes")
	var scripts: PackedStringArray = _stalkleheads_scripts()
	assert_gt(scripts.size(), 20, "expected to find the StalkleHeads scripts")
	for script: String in scripts:
		assert_true(FileAccess.file_exists(script), "%s should exist" % script)
	for scene: String in TABLE_ROW_SCENES:
		assert_true(FileAccess.file_exists(scene), "%s should exist" % scene)

	var documents: PackedStringArray = _files_under(DOCS_DIR, ".md")
	assert_gt(documents.size(), 5, "expected to find the project's documentation")
	assert_true(
		"%s/decisions.md" % DOCS_DIR in documents,
		"a known document should be among those scanned",
	)


# ---------------------------------------------------------- the predicates


func _is_comment(line: String) -> bool:
	return line.strip_edges().begins_with("#")


func _is_inline_connect(line: String) -> bool:
	return line.contains(".connect(func")


func _is_emit_connect(line: String) -> bool:
	var at: int = line.find(".connect(")
	if at == -1:
		return false
	return line.substr(at + 9).contains(".emit)")


## Catches `.connect( func`, which the inline rule misses for the space, and a
## `.connect(` that ends its line. A split connection puts its target on the
## next line, where a one-line scan cannot see whether it has a name, so it is
## not allowed at all. None exist today (docs/test-audit.md FC3).
func _is_unnamed_connect(line: String) -> bool:
	var at: int = line.find(".connect(")
	if at == -1:
		return false
	var rest: String = line.substr(at + 9).strip_edges()
	return rest.is_empty() or rest.begins_with("func")


func _is_unwrapped_tooltip(line: String) -> bool:
	var at: int = line.find("tooltip_text = ")
	if at == -1 or _is_comment(line):
		return false
	var value: String = line.substr(at + 15).strip_edges()
	if value.contains("TermTips.fit("):
		return false
	var is_literal: bool = value.begins_with("\"") and value.ends_with("\"") and value.count("\"") == 2
	return not (is_literal and value.length() - 2 <= TermTips.MAX_CHARS)


## Seen one line at a time, a split conditional shows as a line that is only a
## condition (`if x > 3` with no colon), a line that starts with `else` and is
## not an else block, or a line that ends on `if` or `else`. The first form was
## the only one checked until D322; five two-line splits had got past it.
func _is_split_conditional(line: String) -> bool:
	if _is_comment(line):
		return false
	var trimmed: String = line.strip_edges()
	if trimmed.begins_with("if ") or trimmed.begins_with("else "):
		return not trimmed.ends_with(":")
	return trimmed.ends_with(" if") or trimmed.ends_with(" else")


func _names_money_as_coins(line: String) -> bool:
	var word: RegEx = RegEx.create_from_string("(?i)(?<![a-z])coins?(?![a-z])")
	return word.search(line) != null


func _is_packed_export_with_literal(line: String) -> bool:
	if not line.begins_with("@export"):
		return false
	var at: int = line.find(": Packed")
	if at == -1:
		return false
	return line.substr(at).replace(" ", "").contains("Array=[")


func _is_source_placeholder(line: String) -> bool:
	for marker: String in PLACEHOLDER_MARKERS:
		if line.contains(marker):
			return true
	return false


func _is_doc_placeholder(line: String) -> bool:
	return _doc_placeholder.search(line) != null


## Every marker in PLACEHOLDER_MARKERS as one pattern. An all-letter marker may
## not have a letter on either side; the others match anywhere.
static func _doc_placeholder_pattern() -> String:
	var parts: PackedStringArray = []
	var letters: RegEx = RegEx.create_from_string("^[A-Z]+$")
	for marker: String in PLACEHOLDER_MARKERS:
		var escaped: String = marker.replace("{", "\\{").replace("}", "\\}")
		if letters.search(marker) != null:
			parts.append("(?<![A-Za-z])%s(?![A-Za-z])" % escaped)
		else:
			parts.append(escaped)
	return "|".join(parts)


func _is_stray_print(line: String) -> bool:
	if _is_comment(line):
		return false
	var trimmed: String = line.strip_edges()
	if trimmed.begins_with("print(MIGRATION_LOG,"):
		return false
	return _print_call.search(trimmed) != null or trimmed.contains("[TRACE]")


## Node base classes, tree lookups and autoloads, named in project.godot's
## `[autoload]` section (only `Audio` today; add a new one here).
func _is_node_use(line: String) -> bool:
	if _is_comment(line):
		return false
	return _node_use.search(line) != null


func _is_global_random(line: String) -> bool:
	if _is_comment(line):
		return false
	return _global_random.search(line) != null


## `@rpc` with all three modes: who may call, where it runs, how it travels.
## A channel number after them is allowed.
func _is_rpc_without_modes(line: String) -> bool:
	if not line.strip_edges().begins_with("@rpc"):
		return false
	return _rpc_with_modes.search(line.strip_edges()) == null


func _is_scene_theme_override(line: String) -> bool:
	return line.begins_with("theme_override_")


func _is_script_theme_override(line: String) -> bool:
	return not _is_comment(line) and _script_theme_override.search(line) != null


## A minimum size given as a number of pixels. A value that multiplies is a
## count times a unit (`PRICE_CHARS * CellRow.CELL_WIDTH`) and passes; so does
## a `-1` handed to a measuring call, which is Godot's "no limit".
func _is_pixel_minimum_size(line: String) -> bool:
	if _is_comment(line):
		return false
	var found: RegExMatch = _minimum_size_set.search(line)
	if found == null:
		return false
	var value: String = found.get_string(2)
	return not value.contains("*") and _nonzero_number.search(value) != null


func _is_hand_built_row(line: String) -> bool:
	return not _is_comment(line) and line.contains("HBoxContainer.new()")


func _is_typed_sort_mark(line: String) -> bool:
	return not _is_comment(line) and _typed_sort_mark.search(line) != null


func _is_fund_level_read(line: String) -> bool:
	return _fund_level_read.search(line) != null


func _is_root_path(line: String) -> bool:
	if _is_comment(line):
		return false
	return line.contains("\"/root") or line.contains("$\"/root") or line.contains("^\"/root")
