extends GutTest
## Starts the Godot editor, headless, on this project with the News Flow
## tool's smoke check switched on (`addons/news_flow_chart/editor/
## editor_smoke_check.gd`, decisions.md D300): it opens every news item in the
## Inspector and then the News Flow tab, and quits.
##
## **Why a test starts the editor.** Inside the editor news books and items are
## placeholders, which no other test ever sees. Code that reads one wrongly can
## crash Godot itself; that reached the owner's editor once with every other
## test passing (D300). This is the only test that would have caught it.
##
## It takes about half a minute: the editor scans the project first.

## Safety net: the editor stops after this many frames even if the check
## never finishes.
const MAX_FRAMES: int = 20000


func test_the_editor_opens_every_news_item_and_the_news_flow_tab_without_crashing() -> void:
	var report_path: String = ProjectSettings.globalize_path("user://news_flow_smoke_check.txt")
	DirAccess.remove_absolute(report_path)
	var output: Array = []
	var arguments: PackedStringArray = [
		"--headless", "--editor",
		"--path", ProjectSettings.globalize_path("res://"),
		"--quit-after", str(MAX_FRAMES),
		"--", "--news-flow-smoke-check",
	]
	var exit_code: int = OS.execute(OS.get_executable_path(), arguments, output, true)
	var report: String = ""
	if FileAccess.file_exists(report_path):
		report = FileAccess.get_file_as_string(report_path)
	var lines: PackedStringArray = report.strip_edges().split("
")
	var last: String = lines[lines.size() - 1]
	assert_true(last.begins_with("NEWS FLOW SMOKE CHECK PASSED"),
		"the editor got through every news item and the tab; it stopped at: %s" % last)
	assert_eq(exit_code, 0, "and quit cleanly, not by crashing")
