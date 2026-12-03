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

func test_no_inline_function_is_connected_to_a_signal() -> void:
	# `connect(func() -> void: thing.emit(x))` is the style that prompted this
	# file. It reads as nonsense to anyone who has not met a lambda, it buries
	# behaviour inside wiring, and it cannot be found by searching for a name.
	# Give it a name: `connect(_on_kick_button_pressed)`.
	var offenders: PackedStringArray = _offenders(
		func(line: String) -> bool: return line.contains(".connect(func")
	)
	assert_eq(offenders, PackedStringArray(), "inline functions connected to signals")


func test_no_signal_is_connected_straight_to_another_signals_emit() -> void:
	# `connect(play_requested.emit)` works, but passing one signal's `emit` as
	# a callable is a Godot idiom rather than something readable. A named
	# method that emits is one more line and says what it is for.
	var offenders: PackedStringArray = _offenders(
		func(line: String) -> bool:
			var at: int = line.find(".connect(")
			if at == -1:
				return false
			return line.substr(at + 9).contains(".emit)")
	)
	assert_eq(offenders, PackedStringArray(), "signals connected to another signal's emit")


func test_every_connection_target_has_a_name() -> void:
	# The general form of both rules above: whatever is connected must be
	# something a reader can go and look up.
	var offenders: PackedStringArray = _offenders(
		func(line: String) -> bool:
			var at: int = line.find(".connect(")
			if at == -1:
				return false
			var target: String = line.substr(at + 9).strip_edges()
			# A connection split across lines puts the target on the next one;
			# that is caught by the inline-function rule instead.
			if target.is_empty():
				return false
			return target.begins_with("func")
	)
	assert_eq(offenders, PackedStringArray(), "connections to something unnamed")


func test_every_tooltip_is_wrapped_to_the_house_width() -> void:
	# Godot draws a tooltip one line per newline, so a long one runs across
	# the screen and is pushed against its far edge, away from the pointer.
	# Every tooltip goes through `TermTips.fit`, which wraps at `MAX_CHARS`
	# (D184). The year-by-year list missed it and its long years ran off the
	# screen, found in play on 2026-12-03 (D309). A short literal needs no
	# wrapping and is allowed as it is.
	var offenders: PackedStringArray = _offenders(
		func(line: String) -> bool:
			var at: int = line.find("tooltip_text = ")
			if at == -1 or line.strip_edges().begins_with("#"):
				return false
			var value: String = line.substr(at + 15).strip_edges()
			if value.contains("TermTips.fit("):
				return false
			var is_literal: bool = (
				value.begins_with("\"") and value.ends_with("\"")
				and value.count("\"") == 2
			)
			return not (is_literal and value.length() - 2 <= TermTips.MAX_CHARS)
	)
	assert_eq(offenders, PackedStringArray(), "tooltips not wrapped by TermTips.fit")


func test_no_conditional_expression_is_split_across_lines() -> void:
	# GDScript allows `value_if_true if condition else value_if_false`, and on
	# one short line it reads fine. Split across three lines it puts the
	# condition in the middle, after the answer, which is backwards for anyone
	# reading top to bottom. An if/else block says the same thing in the order
	# a person thinks it.
	#
	# Matches a line that is only a condition: `if x > 3` with no colon, which
	# can only be the middle of a split conditional expression.
	var offenders: PackedStringArray = _offenders(
		func(line: String) -> bool:
			var trimmed: String = line.strip_edges()
			if not trimmed.begins_with("if "):
				return false
			return not trimmed.ends_with(":")
	)
	assert_eq(offenders, PackedStringArray(), "conditional expressions split over lines")


func test_no_exported_packed_array_defaults_to_an_array_literal() -> void:
	# `@export var words: PackedStringArray = []` works in the game, but the
	# editor shows the field as empty: the Inspector never shows what the
	# `.tres` file holds, and saving the file from the editor writes the empty
	# list back over it. Seen in Godot 4.7.2 on scripts without `@tool`, which
	# the editor does not run. Write `= PackedStringArray()` (or the matching
	# Packed type) and the editor shows the file's values. Typed
	# `Array[...] = []` exports are not affected. Found when
	# src/data/chat/keywords.tres showed no words (decisions.md D257).
	var offenders: PackedStringArray = _offenders(
		func(line: String) -> bool:
			if not line.begins_with("@export"):
				return false
			var at: int = line.find(": Packed")
			if at == -1:
				return false
			return line.substr(at).replace(" ", "").contains("Array=[")
	)
	assert_eq(offenders, PackedStringArray(), "exported Packed arrays defaulting to []")


func test_no_source_file_has_a_leftover_placeholder() -> void:
	# A substitution that did not happen. Thirteen literal "DASH" markers once
	# shipped in doc comments this way, and later five "—" ones — a second
	# placeholder, used by the same kind of script, that this check did not
	# know to look for. Add the marker here the moment you invent it.
	var offenders: PackedStringArray = _offenders(
		func(line: String) -> bool:
			if line.contains("{WARN}") or line.contains("ARROW"):
				return true
			return line.contains("DASH") or line.contains("@@")
	)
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
	var offenders: PackedStringArray = _offenders(
		func(line: String) -> bool:
			var trimmed: String = line.strip_edges()
			if trimmed.begins_with("#"):
				return false
			if trimmed.begins_with("print(MIGRATION_LOG,"):
				return false
			return trimmed.begins_with("print(") or trimmed.contains("[TRACE]")
	)
	assert_eq(offenders, PackedStringArray(), "stray print statements")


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
	var offenders: PackedStringArray = _offenders_in(
		_files_under(DOCS_DIR, ".md"),
		func(line: String) -> bool:
			# "DASH" as a word, so prose that legitimately contains the letters
			# inside a longer word is left alone.
			if line.contains(" DASH ") or line.contains("{WARN}") or line.contains("@@"):
				return true
			return line.begins_with("DASH ") or line.ends_with(" DASH")
	)
	assert_eq(offenders, PackedStringArray(), "unsubstituted placeholders in docs")


## The table of contents at the top of `docs/manual-testing.md` (added
## 2026-12-01 at the owner's request): every lettered section, "### BD - ...",
## has an `<a id="section-bd"></a>` line just above it and a link in the
## table. A section added without either would be missing from the table, and
## nobody would notice until they went looking for it.
func test_every_manual_test_section_is_in_the_table_of_contents() -> void:
	var lines: PackedStringArray = _lines_of("res://docs/manual-testing.md")
	var text: String = "
".join(lines)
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

	var documents: PackedStringArray = _files_under(DOCS_DIR, ".md")
	assert_gt(documents.size(), 5, "expected to find the project's documentation")
	assert_true(
		"%s/decisions.md" % DOCS_DIR in documents,
		"a known document should be among those scanned",
	)
