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
## It takes a minute or two: the editor scans the project first. So it is not
## in the everyday suite; docs/testing.md has the command (D461).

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
	# The pass line alone would also be written after opening nothing, if the
	# books were not found or a list name stopped matching (docs/test-audit.md
	# FC9), so the count it carries must be every shipped item.
	var shipped: int = _shipped_item_count()
	assert_gt(shipped, 0, "the news books were found")
	assert_true(last.contains(": %d news items opened" % shipped),
		"every one of the %d shipped news items was opened: %s" % [shipped, last])


## Every item in every news book, counted here rather than by the check
## itself, so a mistake in the check's own walk cannot agree with itself.
func _shipped_item_count() -> int:
	var count: int = 0
	for file_name: String in DirAccess.get_files_at(ContentLibrary.NEWS_DIR):
		if not file_name.ends_with(".tres"):
			continue
		var book: NewsBook = load("%s/%s" % [ContentLibrary.NEWS_DIR, file_name]) as NewsBook
		if book == null:
			continue
		count += book.market_news.size() + book.industry_reports.size() + book.company_news.size()
		count += book.whispers.size() + book.chatter.size()
	return count
