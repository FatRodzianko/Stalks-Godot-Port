extends SceneTree
## The content coverage page (decisions.md D346): which StalkleHeads news
## lines, whispers and desk-trader chat replies are written, and which are
## still to write, for every company and industry.
##
##     <godot> --headless --script res://tools/content_coverage.gd
##
## Writes `content_coverage.html` in the project folder (gitignored) and prints
## the totals. A path given after `--` is written instead (the tests use one
## under `user://`). The News Flow tab's **Update report** button runs this
## same script (D348). Open the page in any web browser. Nothing in it is kept
## by hand: run this again after writing lines and the page is current.
##
## What counts as required is `tools/content_coverage/requirements.cfg`; how
## each slot is decided is `ContentCoverage`. How to read the page:
## docs/development.md, "Checking what is left to write".


const OUTPUT_PATH: String = "res://content_coverage.html"


func _initialize() -> void:
	quit(_run())


func _run() -> int:
	var library: ContentLibrary = ContentLibrary.load_from()
	library.load_fundamentals()
	var required: Dictionary[StringName, bool] = CoveragePage.read_requirements(CoveragePage.REQUIREMENTS_PATH)
	if required.is_empty():
		printerr("Cannot read %s" % CoveragePage.REQUIREMENTS_PATH)
		return 1

	var coverage := ContentCoverage.new(
		library.companies, library.industries, library.news, library.chat, required,
	)
	var generated: String = Time.get_datetime_string_from_system(false, true)
	var page_data: Dictionary = CoveragePage.data(coverage, library.industries, library.all_problems(), generated)
	var template: String = FileAccess.get_file_as_string(CoveragePage.TEMPLATE_PATH)
	var page: String = CoveragePage.render(template, page_data)
	if page.is_empty():
		printerr("The page template at %s is missing its data marker" % CoveragePage.TEMPLATE_PATH)
		return 1

	var output_path: String = OUTPUT_PATH
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	if not arguments.is_empty():
		output_path = arguments[0]
	var file: FileAccess = FileAccess.open(output_path, FileAccess.WRITE)
	if file == null:
		printerr("Cannot write %s" % output_path)
		return 1
	file.store_string(page)
	file.close()

	var totals: Array[int] = coverage.totals()
	print("Content coverage: %d of %d required slots written, %d pending." % [
		totals[0], totals[1], totals[1] - totals[0],
	])
	var problems: Array[String] = library.all_problems()
	if not problems.is_empty():
		print("The content has %d problem(s); the page lists them." % problems.size())
	print("Page: %s" % ProjectSettings.globalize_path(output_path))
	return 0

