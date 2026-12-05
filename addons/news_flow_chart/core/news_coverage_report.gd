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


const TOOL_SCRIPT: String = "res://tools/content_coverage.gd"
const PAGE_PATH: String = "res://content_coverage.html"
## The line the tool prints with its totals.
const TOTALS_PREFIX: String = "Content coverage:"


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
