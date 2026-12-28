@tool
extends Node
## A check that the News Flow tool does not crash the editor (decisions.md
## D300). Runs only when the editor is started with
## `-- --news-flow-smoke-check` after its other arguments; the plugin adds it
## then and never otherwise.
##
## **Why it exists.** Inside the editor every news book and news item is a
## *placeholder* (D224): Godot keeps its stored fields but runs none of its
## code, and a field its file does not set comes back null. Code that reads
## such a field directly can crash Godot outright. No ordinary test sees a
## placeholder, because tests run the game's code on real resources, so a
## crash of this kind reached the owner's editor once (D300) with every test
## passing. This opens what the owner opens, in a real (headless) editor:
## every news item in the Inspector, then the News Flow tab.
##
## It writes each step to `REPORT_PATH`, flushed line by line, so after a
## crash the file's last line names the item being opened. On success the last
## line starts with `PASSED_LINE`, and it quits with exit code 0. A crash ends
## the process without that line, and `tests/on_demand/test_editor_smoke_check.gd`
## fails. (A file, not printing: shipped code does not print, which
## `test_conventions.gd` checks.)


## The command-line switch, after `--`, that turns the check on.
const SWITCH: String = "--news-flow-smoke-check"

## Where each step is written.
const REPORT_PATH: String = "user://news_flow_smoke_check.txt"

## What the last line of a run that got through everything starts with.
const PASSED_LINE: String = "NEWS FLOW SMOKE CHECK PASSED"

## Frames to wait between steps, so the Inspector and the tab are built and
## drawn before the next one.
const SETTLE_FRAMES: int = 3

## The tab to open at the end.
var tab_name: String = ""

var _report: FileAccess = null


## Whether the editor was started with the switch.
static func requested() -> bool:
	return OS.get_cmdline_user_args().has(SWITCH)


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	_report = FileAccess.open(REPORT_PATH, FileAccess.WRITE)
	var file_system: EditorFileSystem = EditorInterface.get_resource_filesystem()
	while file_system.is_scanning():
		await get_tree().process_frame
	var opened: int = 0
	for book: NewsBook in _books():
		for list_name: StringName in [&"market_news", &"industry_reports", &"company_news", &"whispers", &"chatter"]:
			var lines: Variant = book.get(list_name)
			if not lines is Array:
				continue
			for line: Variant in lines:
				var item: Resource = line as Resource
				if item == null:
					continue
				_note("opening %s" % item.get("id"))
				EditorInterface.inspect_object(item)
				await _settle()
				opened += 1
	EditorInterface.inspect_object(null)
	_note("opening the %s tab" % tab_name)
	EditorInterface.set_main_screen_editor(tab_name)
	await _settle()
	_note("%s: %d news items opened in the Inspector, and the %s tab" % [PASSED_LINE, opened, tab_name])
	_report.close()
	get_tree().quit(0)


## The editor's own copies of the books, as the Inspector would open them.
func _books() -> Array[NewsBook]:
	var found: Array[NewsBook] = []
	for path: String in NewsBookEditor.load_books(ContentLibrary.NEWS_DIR).keys():
		found.append(load(path) as NewsBook)
	return found


## Writes one step to the report and flushes it, so it survives a crash.
func _note(step: String) -> void:
	if _report == null:
		return
	_report.store_line(step)
	_report.flush()


func _settle() -> void:
	for _frame: int in SETTLE_FRAMES:
		await get_tree().process_frame
