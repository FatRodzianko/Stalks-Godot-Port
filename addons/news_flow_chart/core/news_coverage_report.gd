class_name NewsCoverageReport
extends RefCounted
## What the News Flow tab's **Update report** button runs: the content coverage
## page (decisions.md D346, D348), which shows what is written and what is still
## to write for every company and industry.
##
## **It runs in a separate Godot process, like the Problems check.** Inside the
## editor every news item is a placeholder whose methods cannot run (D224), and
## the coverage code calls them. So `run` starts the same Godot executable
## headless on `tools/content_coverage.gd`, the same script a person can run
## from PowerShell (docs/development.md, "Checking what is left to write"). It
## writes `content_coverage.html` in the project folder and prints its totals.
## It reads the books **as saved on disk**.
##
## **It also rewrites itself when the editor opens** (decisions.md D363), if
## any file it is made from is newer than the page: news pulled from the phone
## (`pull.ps1`), a `git pull`, an edit in a text editor. The editor plugin
## calls `start_if_stale`, which runs the same tool without waiting for it.


const TOOL_SCRIPT: String = "res://tools/content_coverage.gd"
const PAGE_PATH: String = "res://content_coverage.html"
## The line the tool prints with its totals.
const TOTALS_PREFIX: String = "Content coverage:"
## What the page is made from: every file under these folders, and these
## files. One newer than the page makes it stale.
const SOURCE_DIRS: PackedStringArray = ["res://src/data"]
const SOURCE_FILES: PackedStringArray = [
	TOOL_SCRIPT,
	"res://tools/content_coverage/page_template.html",
	"res://tools/content_coverage/requirements.cfg",
]


## Writes the page again and returns what to show: the tool's totals line, or
## why it failed. `ok` is true only when the page was written. `page_path`
## writes it somewhere else; the tests give one under `user://`.
static func run(page_path: String = PAGE_PATH) -> Dictionary:
	var arguments: PackedStringArray = [
		"--headless",
		"--path", ProjectSettings.globalize_path("res://"),
		"--script", TOOL_SCRIPT,
		"--", ProjectSettings.globalize_path(page_path),
	]
	var output: Array = []
	var exit_code: int = OS.execute(OS.get_executable_path(), arguments, output, true)
	var printed: String = ""
	for chunk: Variant in output:
		printed += str(chunk)
	return result_of(exit_code, printed)


## Whether the page at `page_path` is missing or older than any file it is
## made from.
static func is_stale(
	page_path: String = PAGE_PATH,
	source_dirs: PackedStringArray = SOURCE_DIRS,
	source_files: PackedStringArray = SOURCE_FILES,
) -> bool:
	if not FileAccess.file_exists(page_path):
		return true
	var page_time: int = FileAccess.get_modified_time(page_path)
	for path: String in source_files:
		if FileAccess.file_exists(path) and FileAccess.get_modified_time(path) > page_time:
			return true
	for dir: String in source_dirs:
		if _newest_in(dir) > page_time:
			return true
	return false


## When the page is stale, starts the tool to write it again, and returns at
## once: the editor does not wait for it. True when it was started.
static func start_if_stale(page_path: String = PAGE_PATH) -> bool:
	if not is_stale(page_path):
		return false
	var arguments: PackedStringArray = [
		"--headless",
		"--path", ProjectSettings.globalize_path("res://"),
		"--script", TOOL_SCRIPT,
		"--", ProjectSettings.globalize_path(page_path),
	]
	return OS.create_process(OS.get_executable_path(), arguments) > 0


## The newest modified time of any file under `dir`, 0 when there is none.
static func _newest_in(dir: String) -> int:
	var newest: int = 0
	var access: DirAccess = DirAccess.open(dir)
	if access == null:
		return 0
	for file: String in access.get_files():
		newest = maxi(newest, FileAccess.get_modified_time(dir.path_join(file)))
	for sub: String in access.get_directories():
		newest = maxi(newest, _newest_in(dir.path_join(sub)))
	return newest


## What a run that exited with `exit_code` and printed `printed` means.
static func result_of(exit_code: int, printed: String) -> Dictionary:
	var totals: String = ""
	for line: String in printed.split("\n"):
		if line.strip_edges().begins_with(TOTALS_PREFIX):
			totals = line.strip_edges()
	if exit_code == 0 and not totals.is_empty():
		return {&"ok": true, &"message": totals}
	return {&"ok": false, &"message": "The report did not update (Godot exited with code %d)." % exit_code}


## Opens the page in the computer's web browser.
static func open_page() -> void:
	OS.shell_open(ProjectSettings.globalize_path(PAGE_PATH))
