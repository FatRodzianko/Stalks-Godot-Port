extends GutTest
## The remote news editor's Godot side (tools/news_inbox/, decisions.md D356,
## D357, D360): the line made for each coverage cell, the text writer, the request
## checks, the `p` ids, and File away. The GitHub workflow and the page are
## not tested here; docs/testing.md says how they were checked.
##
## Nothing here touches src/data/news/: books are written and loaded only in
## this run's own scratch folder (D318).


const CRASH: int = 0
const FLAT: int = 2
const UP: int = 3

## The inbox book as File away leaves it, empty, written out here rather than
## read from `NewsInbox.BOOK_PATH`. That file is the phone's: it fills up and
## is emptied again every day, and the writer tests below must not change
## with it. `test_every_shipped_book_passes_the_section_check` still reads the
## real one. The header is the real file's, uid and all, because the writer
## refuses a book whose header is any other shape.
const EMPTY_INBOX: String = """[gd_resource type="Resource" script_class="NewsBook" format=3 uid="uid://bob8uy6yni4b7"]

[ext_resource type="Script" uid="uid://hdwh1gbiv1nl" path="res://src/data/npc_chatter.gd" id="1_u5fww"]
[ext_resource type="Script" uid="uid://bmr5nkcpgvsmo" path="res://src/data/company_news.gd" id="2_lywld"]
[ext_resource type="Script" uid="uid://bn57xwtijt6bb" path="res://src/data/industry_report.gd" id="3_oyget"]
[ext_resource type="Script" uid="uid://biomufjm1u64f" path="res://src/data/market_news.gd" id="4_c5isr"]
[ext_resource type="Script" uid="uid://dbw7v33qp1gq1" path="res://src/data/news_book.gd" id="5_ho1wm"]
[ext_resource type="Script" uid="uid://bo8a8il38w0ac" path="res://src/data/whisper.gd" id="6_y6yql"]

[resource]
script = ExtResource("5_ho1wm")
"""

## Inside this run's own folder (D318), so two runs side by side cannot
## empty each other's books.
var _scratch_dir: String = UserSettings.file_path.get_base_dir().path_join("news_inbox_test")


func before_each() -> void:
	DirAccess.make_dir_recursive_absolute(_scratch_dir)


func after_each() -> void:
	for file_name: String in DirAccess.get_files_at(_scratch_dir):
		DirAccess.remove_absolute(_scratch_dir.path_join(file_name))


# ----------------------------------------------------------- slot templates

## The one test that ties SlotTemplates to ContentCoverage (D60): a line made
## for every cell, once written, fills that very cell. A world of one
## industry and two companies; every line is added at once and counted once.
func test_the_line_made_for_each_cell_fills_that_cell() -> void:
	var pets: IndustryDefinition = IndustryDefinition.new()
	pets.id = &"pets"
	pets.display_name = "Pets"
	var companies: Array[CompanyProfile] = [_company(&"cat", "Cat Co"), _company(&"dog", "Dog Co")]
	var industries: Array[IndustryDefinition] = [pets]
	var empty: ContentCoverage = ContentCoverage.new(companies, industries, NewsContent.new(), NpcChatContent.new())

	# Every cell of the cat's rows, the industry's own rows (its rows about
	# one company are the cat's industry-news row again) and the global rows.
	var slots: Array[Dictionary] = []
	for row: Dictionary in empty.company_rows(companies[0]):
		slots.append_array(_slots(row, &"cat", false))
	for row: Dictionary in empty.industry_rows(pets):
		if row["key"] != ContentCoverage.INDUSTRY_COMPANY_MOVE:
			slots.append_array(_slots(row, &"pets", true))
	for row: Dictionary in empty.global_rows():
		slots.append_array(_slots(row, &"", false))

	# A paired row's line goes with the market line made for the market cell
	# beside it (D361); the market rows come first, so that line is made.
	var news: NewsContent = NewsContent.new()
	var made: Array[Dictionary] = []
	var made_ids: Dictionary[String, StringName] = {}
	for slot: Dictionary in slots:
		var market_row: StringName = SlotTemplates.market_row_of(slot["key"])
		var pair: StringName = made_ids.get("%s|%s|%d" % [slot["subject"], market_row, slot["cell"]], &"")
		var line: Resource = SlotTemplates.make_line(slot["key"], slot["subject"], slot["industry"], slot["cell"], companies, pair)
		if slot["not_needed"]:
			assert_null(line, "%s cell %d is not written from the page" % [slot["key"], slot["cell"]])
			continue
		assert_not_null(line, "%s cell %d has a line" % [slot["key"], slot["cell"]])
		if line == null:
			continue
		var id: StringName = StringName("t_%d" % made.size())
		line.set("id", id)
		for field: StringName in [&"headline", &"text"]:
			if field in line:
				line.set(field, "Written words")
		_add(news, line)
		made.append({"slot": slot, "id": id})
		made_ids["%s|%s|%d" % [slot["subject"], slot["key"], slot["cell"]]] = id
	assert_gt(made.size(), 50, "most cells are written from the page")

	var counted: ContentCoverage = ContentCoverage.new(companies, industries, news, NpcChatContent.new())
	var rows: Dictionary[String, Dictionary] = {}
	for row: Dictionary in counted.company_rows(companies[0]):
		rows["cat|%s" % row["key"]] = row
	for row: Dictionary in counted.industry_rows(pets):
		rows["pets|%s" % row["key"]] = row
	for row: Dictionary in counted.global_rows():
		rows["|%s" % row["key"]] = row
	for each: Dictionary in made:
		var slot: Dictionary = each["slot"]
		var row: Dictionary = rows["%s|%s" % [slot["subject"], slot["key"]]]
		var any_cell: bool = slot["key"] in [ContentCoverage.SQUEEZE_WHISPER, ContentCoverage.SQUEEZE_ENDS_WHISPER]
		var found: bool = false
		for index: int in (row["cells"] as Array).size():
			var cell: Dictionary = row["cells"][index]
			if (any_cell or index == slot["cell"]) and cell["state"] == ContentCoverage.State.DONE and (cell["ids"] as Array).has(String(each["id"])):
				found = true
		assert_true(found, "%s cell %d is DONE with %s" % [slot["key"], slot["cell"], each["id"]])


## A paired line goes only with a market line aimed at the company, linked
## to nothing and with no pair yet (D361).
func test_a_paired_line_goes_only_with_a_market_line_free_to_pair() -> void:
	var news: NewsContent = NewsContent.new()
	for each: Array in [[&"mkt_free", &"cat"], [&"mkt_taken", &"cat"], [&"mkt_other", &"dog"], [&"mkt_follows", &"cat"]]:
		var market: MarketNews = MarketNews.new()
		market.id = each[0]
		market.target_company = each[1]
		news.market_news.append(market)
	news.market_news[3].requires = [&"mkt_elsewhere"]
	var pair_of_taken: CompanyNews = CompanyNews.new()
	pair_of_taken.id = &"cnews_cat_any_1"
	pair_of_taken.company_id = &"cat"
	pair_of_taken.requires_same_year = [&"mkt_taken"]
	news.company_news.append(pair_of_taken)
	var offered: Array[String] = SlotTemplates.pair_candidates(news, ["mkt_free", "mkt_taken", "mkt_other", "mkt_follows"], &"cat")
	assert_eq(offered, ["mkt_free"] as Array[String], "taken, someone else's and a follower are not offered")
	assert_eq(SlotTemplates.pair_candidates(news, ["mkt_taken"], &"cat"), [] as Array[String])

	var line: Resource = SlotTemplates.make_line(ContentCoverage.COMPANY_PAIRED_MARKET, &"cat", false, CRASH, [], &"mkt_free")
	assert_true(line is CompanyNews)
	assert_eq((line as CompanyNews).requires_same_year, [&"mkt_free"] as Array[StringName])
	assert_null(SlotTemplates.make_line(ContentCoverage.COMPANY_PAIRED_MARKET, &"cat", false, CRASH, []), "no pair, no line")
	assert_null(SlotTemplates.make_line(ContentCoverage.COMPANY_PAIRED_OWN, &"cat", false, FLAT, [], &"mkt_free"), "the flat own-move cell is not needed")

	var bad: NewsRequest = NewsRequest.parse(JSON.stringify({"action": "add", "slot": {"row": "company_news_paired_market_move",
		"subject": "cat", "subject_kind": "company", "cell": 0, "pair": "x\"]
[sub_resource"}, "fields": {}}))
	assert_ne(bad.error, "", "a pair is a name like any other (D358)")


## D369: a new market line starts with its move's amount, for a company and
## an industry, on the market-move row and the own-move row, and the page is
## told it as the form's starting value.
func test_a_new_market_line_starts_with_its_moves_amount() -> void:
	var companies: Array[CompanyProfile] = [_company(&"cat", "Cat Co")]
	var expected: Array[int] = [-10, -5, 5, 10, 15]
	for cell: int in 5:
		for is_industry: bool in [false, true]:
			var subject: StringName = &"pets" if is_industry else &"cat"
			var market: MarketNews = SlotTemplates.make_line(ContentCoverage.MARKET_MOVE, subject, is_industry, cell, companies)
			assert_eq(market.amount, expected[cell], "market move, cell %d" % cell)
			var shown: Dictionary = SlotTemplates.describe(market)
			assert_eq(shown["defaults"], {"amount": expected[cell]})
			assert_false(String(shown["fixed"]).contains("Amount"), "the amount is not a fixed field")
			assert_eq(market.amount, expected[cell], "describing it changes nothing")
			var own: MarketNews = SlotTemplates.make_line(ContentCoverage.MARKET_OWN_MOVE, subject, is_industry, cell, companies)
			if cell == FLAT:
				assert_null(own, "own-move flat is not needed (D355)")
			else:
				assert_eq(own.amount, expected[cell], "own move, cell %d" % cell)
	var whisper: Resource = SlotTemplates.make_line(ContentCoverage.WHISPER, &"cat", false, UP, companies)
	assert_false(SlotTemplates.describe(whisper).has("defaults"), "only market news has an amount")


func test_a_cell_that_is_not_needed_gets_no_line() -> void:
	var line: Resource = SlotTemplates.make_line(ContentCoverage.MARKET_OWN_MOVE, &"cat", false, FLAT, [_company(&"cat", "Cat Co")])
	assert_null(line, "a market line on its subject's own flat move is not needed (D355)")
	assert_null(SlotTemplates.make_line(ContentCoverage.WHISPER, &"cat", false, 5, []), "there is no sixth cell")


func test_the_page_is_told_the_kind_and_the_tokens() -> void:
	var report: Resource = SlotTemplates.make_line(ContentCoverage.INDUSTRY_OWN_MOVE, &"pets", true, UP, [])
	var described: Dictionary = SlotTemplates.describe(report)
	assert_eq(described["kind"], "industry_report")
	assert_eq(described["tokens"], [NewsSelector.INDUSTRY_TOKEN], "industry news names no company")


# ----------------------------------------------------------- the text writer

func test_an_appended_line_loads_back_with_its_fields_and_the_rest_unchanged() -> void:
	var before: String = EMPTY_INBOX
	var lines_before: int = _load(before).market_news.size()
	var market: Resource = SlotTemplates.make_line(ContentCoverage.MARKET_MOVE, &"cat", false, CRASH, [])
	market.set("id", &"mkt_test_p1")
	market.set("headline", "He said \"sell\" \\ twice")
	market.set("text", "Line one\nLine two for {company}")
	market.set("amount", -3)
	var written: Dictionary = NewsBookTextWriter.append_line(before, market)
	assert_eq(written[NewsBookTextWriter.ERROR], "")
	var book: NewsBook = _load(written[NewsBookTextWriter.TEXT])
	assert_eq(book.market_news.size(), lines_before + 1)
	var loaded: MarketNews = book.market_news.back()
	assert_eq(loaded.id, &"mkt_test_p1")
	assert_eq(loaded.headline, "He said \"sell\" \\ twice")
	assert_eq(loaded.text, "Line one\nLine two for {company}")
	assert_eq(loaded.amount, -3)
	assert_eq(NewsSnapshot.line_text(loaded), NewsSnapshot.line_text(market), "every field as written")
	# The book's own list of market news is the one line that may change: it
	# gains the new line's entry. It is there only once the inbox already
	# holds a market line.
	var old_lines: PackedStringArray = before.split("\n", false)
	var kept: int = 0
	var expected: int = 0
	for old_line: String in old_lines:
		if old_line.begins_with("market_news = "):
			continue
		expected += 1
		if String(written[NewsBookTextWriter.TEXT]).contains(old_line):
			kept += 1
	assert_eq(kept, expected, "every other line of the old file is still there")


func test_lines_with_conditions_load_back_with_them() -> void:
	var whisper: Resource = SlotTemplates.make_line(ContentCoverage.COMPANY_INDUSTRY_MOVE, &"cat", false, UP, [_company(&"cat", "Cat Co")])
	whisper.set("id", &"cnews_test_p1")
	whisper.set("text", "Written")
	var written: Dictionary = NewsBookTextWriter.append_line(EMPTY_INBOX, whisper)
	var loaded: Resource = _load(written[NewsBookTextWriter.TEXT]).company_news.back()
	assert_eq(NewsSnapshot.line_text(loaded), NewsSnapshot.line_text(whisper), "the move condition came back too")


func test_setting_a_field_changes_only_that_line() -> void:
	var text: String = EMPTY_INBOX
	var lines: Array[Resource] = []
	for index: int in 2:
		var line: Resource = SlotTemplates.make_line(ContentCoverage.WHISPER, &"cat", false, index, [])
		line.set("id", StringName("whisp_test_p%d" % (index + 1)))
		line.set("text", "First words %d" % index)
		text = NewsBookTextWriter.append_line(text, line)[NewsBookTextWriter.TEXT]
		lines.append(line)
	var edited: Dictionary = NewsBookTextWriter.set_fields(text, &"whisp_test_p1", {&"text": "New words"}, lines[0])
	assert_eq(edited[NewsBookTextWriter.ERROR], "")
	var whispers: Array[Whisper] = _load(edited[NewsBookTextWriter.TEXT]).whispers
	assert_eq(whispers[whispers.size() - 2].text, "New words")
	assert_eq(whispers[whispers.size() - 1].text, "First words 1", "the other line is untouched")
	var two_lines: Dictionary = NewsBookTextWriter.set_fields(text, &"whisp_test_p1", {&"text": "Now\n\"two\" lines"}, lines[0])
	var reloaded: Array[Whisper] = _load(two_lines[NewsBookTextWriter.TEXT]).whispers
	assert_eq(reloaded[reloaded.size() - 2].text, "Now\n\"two\" lines", "a text over two lines, with quotes")
	var changed: int = 0
	var old_lines: PackedStringArray = text.split("\n")
	var new_lines: PackedStringArray = String(edited[NewsBookTextWriter.TEXT]).split("\n")
	for index: int in mini(old_lines.size(), new_lines.size()):
		if old_lines[index] != new_lines[index]:
			changed += 1
	assert_eq(changed, 1, "one line of the file changed")
	assert_ne(NewsBookTextWriter.set_fields(text, &"no_such_id", {&"text": "x"}, lines[0])[NewsBookTextWriter.ERROR], "", "an unknown id is refused")


# ----------------------------------------------------------- requests

func test_a_request_is_refused_unless_it_is_well_formed() -> void:
	for json: String in [
		"not json",
		"[1]",
		"{\"action\": \"delete\"}",
		"{\"action\": \"add\"}",
		"{\"action\": \"add\", \"slot\": {\"row\": \"whisper\", \"subject\": \"cat\", \"subject_kind\": \"planet\", \"cell\": 0}}",
		"{\"action\": \"add\", \"slot\": {\"row\": \"whisper\", \"subject\": \"cat\", \"subject_kind\": \"company\", \"cell\": \"two\"}}",
		"{\"action\": \"edit\"}",
		"{\"action\": \"edit\", \"id\": \"x\", \"fields\": [1]}",
	]:
		assert_ne(NewsRequest.parse(json).error, "", "refused: %s" % json)
	var good: NewsRequest = NewsRequest.parse("{\"action\": \"edit\", \"id\": \"whisp_x_1\", \"fields\": {\"text\": \"Hi\"}}")
	assert_eq(good.error, "")
	assert_eq(good.id, &"whisp_x_1")


func test_only_the_owners_fields_are_set_and_only_with_sane_values() -> void:
	var refusals: Array[Dictionary] = [
		{"company_id": "dog"},
		{"id": "mkt_other_1"},
		{"text": 5},
		{"text": "x".repeat(NewsInbox.MAX_TEXT + 1)},
		{"amount": 1.5},
		{"amount": NewsRequest.MAX_AMOUNT + 1},
		{"plays_once": "yes"},
	]
	for fields: Dictionary in refusals:
		var request: NewsRequest = NewsRequest.parse(JSON.stringify({"action": "edit", "id": "x", "fields": fields}))
		var line: MarketNews = MarketNews.new()
		assert_ne(request.apply_to(line), "", "refused: %s" % fields)
	var whisper_amount: NewsRequest = NewsRequest.parse(JSON.stringify({"action": "edit", "id": "x", "fields": {"amount": 2}}))
	assert_ne(whisper_amount.apply_to(Whisper.new()), "", "a whisper has no amount")
	var fine: NewsRequest = NewsRequest.parse(JSON.stringify({"action": "edit", "id": "x", "fields": {"headline": "  Up  ", "amount": -4, "plays_once": true}}))
	var market: MarketNews = MarketNews.new()
	assert_eq(fine.apply_to(market), "")
	assert_eq([market.headline, market.amount, market.plays_once], ["Up", -4, true], "trimmed, whole, and set")


# ----------------------------------------------------------- security (D358)

## The security review's finding: a subject with a quote and a newline wrote a
## GDScript section into the book, which Godot would run when it loaded it.
func test_a_name_that_could_break_out_of_the_book_text_is_refused() -> void:
	var breakout: String = "x\"]\n[sub_resource type=\"GDScript\" id=\"g\"]\nscript/source = \"\"\n"
	for slot: Dictionary in [
		{"row": "industry_news_own_move", "subject": breakout, "subject_kind": "industry", "cell": 0},
		{"row": breakout, "subject": "tech", "subject_kind": "industry", "cell": 0},
		{"row": "whisper", "subject": "Tech", "subject_kind": "industry", "cell": 0},
		{"row": "whisper", "subject": "a]b", "subject_kind": "company", "cell": 0},
	]:
		var request: NewsRequest = NewsRequest.parse(JSON.stringify({"action": "add", "slot": slot, "fields": {}}))
		assert_ne(request.error, "", "refused: %s / %s" % [slot["row"].c_escape(), slot["subject"].c_escape()])
	var edit: NewsRequest = NewsRequest.parse(JSON.stringify({"action": "edit", "id": "whisp_1\"\n[resource]", "fields": {}}))
	assert_ne(edit.error, "", "an edit id is checked too")
	var dashed: NewsRequest = NewsRequest.parse(JSON.stringify({"action": "add", "slot": {"row": "whisper", "subject": "easy-breezy-air", "subject_kind": "company", "cell": 0}, "fields": {}}))
	assert_eq(dashed.error, "", "a real id with dashes is fine")


func test_the_writer_refuses_an_unsafe_id_and_any_section_that_is_not_news() -> void:
	var text: String = EMPTY_INBOX
	var whisper: Whisper = Whisper.new()
	whisper.id = &"whisp_x\"]\n[resource"
	whisper.text = "Written"
	assert_ne(NewsBookTextWriter.append_line(text, whisper)[NewsBookTextWriter.ERROR], "", "an id that is not safe")
	var injected: String = text + "\n[sub_resource type=\"GDScript\" id=\"g\"]\nscript/source = \"\"\n"
	assert_ne(NewsBookTextWriter.unsafe_reason(injected), "", "a GDScript section")
	var foreign: String = text.replace("res://src/data/whisper.gd", "res://elsewhere/whisper.gd")
	assert_ne(NewsBookTextWriter.unsafe_reason(foreign), "", "a script from outside src/data")
	var in_text: Whisper = Whisper.new()
	in_text.id = &"whisp_safe_p1"
	in_text.text = "A line\n[sub_resource type=\"GDScript\" id=\"g\"]"
	var written: String = NewsBookTextWriter.append_line(text, in_text)[NewsBookTextWriter.TEXT]
	assert_eq(NewsBookTextWriter.unsafe_reason(written), "", "the same words inside a quoted text are only words")


func test_every_shipped_book_passes_the_section_check() -> void:
	for file_name: String in DirAccess.get_files_at(ContentLibrary.NEWS_DIR):
		if file_name.ends_with(".tres"):
			var text: String = FileAccess.get_file_as_string(ContentLibrary.NEWS_DIR.path_join(file_name))
			assert_eq(NewsBookTextWriter.unsafe_reason(text), "", file_name)


func test_a_huge_amount_does_not_wrap_round_past_the_limit() -> void:
	for amount: float in [1e19, -1e19, 9.3e18, 1e300]:
		var request: NewsRequest = NewsRequest.parse(JSON.stringify({"action": "edit", "id": "x", "fields": {"amount": amount}}))
		assert_ne(request.apply_to(MarketNews.new()), "", "refused: %s" % amount)


## An edit is refused when the line changed after the page loaded it, so a
## phone edit never writes over a newer one from the PC (D360).
func test_an_edit_of_a_line_that_changed_since_the_page_loaded_it_is_refused() -> void:
	var line: MarketNews = MarketNews.new()
	line.id = &"mkt_x_1"
	line.text = "Newer words from the PC"
	line.amount = -3
	line.plays_once = true
	var stale: NewsRequest = NewsRequest.parse(JSON.stringify({"action": "edit", "id": "mkt_x_1",
		"fields": {"text": "Phone words"}, "seen": {"text": "Old words"}}))
	assert_eq(stale.error, "")
	assert_string_contains(stale.stale_reason(line), "changed after this page loaded it")
	var current: NewsRequest = NewsRequest.parse(JSON.stringify({"action": "edit", "id": "mkt_x_1",
		"fields": {"text": "Phone words", "amount": -4, "plays_once": false},
		"seen": {"text": "Newer words from the PC", "amount": -3, "plays_once": true}}))
	assert_eq(current.stale_reason(line), "", "numbers come back from JSON as floats and still match")
	var unseen: NewsRequest = NewsRequest.parse(JSON.stringify({"action": "edit", "id": "mkt_x_1",
		"fields": {"text": "Phone words"}, "seen": {"headline": "something else"}}))
	assert_eq(unseen.stale_reason(line), "", "only the fields the edit changes are compared")
	var bad: NewsRequest = NewsRequest.parse(JSON.stringify({"action": "edit", "id": "mkt_x_1", "fields": {}, "seen": 5}))
	assert_ne(bad.error, "")


## The page shows, and may edit, every line (D359, D360): every news line of a
## kind the page knows is in the data, with its book and the owner's fields.
func test_the_page_data_holds_every_news_line() -> void:
	var exporter: GDScript = load("res://tools/news_inbox/export_page_data.gd")
	var library: ContentLibrary = ContentLibrary.load_from()
	library.load_fundamentals()
	var coverage: ContentCoverage = ContentCoverage.new(
		library.companies, library.industries, library.news, library.chat,
	)
	var lines: Dictionary = exporter.data(coverage, library, "now")["items"]
	var expected: int = 0
	for line: Resource in library.news.all_lines():
		if not SlotTemplates.KIND_NAMES.has(NewsKind.of(line)):
			continue
		expected += 1
		var id: String = String(line.get("id"))
		assert_true(lines.has(id), id)
		if lines.has(id):
			assert_eq(lines[id]["fields"]["text"], line.get("text"), id)
			assert_true(String(lines[id]["book"]).ends_with(".tres"), id)
	assert_eq(lines.size(), expected)
	assert_gt(expected, 0)


# ----------------------------------------------------------- ids

func test_a_page_id_carries_its_marker_and_counts_on_from_its_own_kind() -> void:
	var market: MarketNews = MarketNews.new()
	market.mood = NewsBands.Mood.BEAR
	market.moves = NewsBands.bit(NewsBands.Move.CRASH)
	var taken: Array[StringName] = [&"mkt_bear_crash_1", &"mkt_bear_crash_7", &"mkt_bear_crash_p2"]
	assert_eq(NewsIdMaker.next_id(market, taken, NewsInbox.ID_MARKER), &"mkt_bear_crash_p3")
	assert_eq(NewsIdMaker.next_id(market, taken), &"mkt_bear_crash_8", "the editor's ids ignore the page's")


# ----------------------------------------------------------- file away

func test_file_away_moves_each_inbox_line_to_its_own_book() -> void:
	var market: NewsBook = NewsBook.new()
	var inbox: NewsBook = NewsBook.new()
	var line: MarketNews = MarketNews.new()
	line.id = &"mkt_bear_crash_p1"
	line.mood = NewsBands.Mood.BEAR
	line.moves = NewsBands.bit(NewsBands.Move.CRASH)
	inbox.market_news.assign([line])
	var books: Dictionary[String, NewsBook] = {
		_scratch_dir.path_join("market.tres"): market,
		_scratch_dir.path_join(NewsBookRouter.INBOX_BOOK): inbox,
	}
	var editor: NewsBookEditor = NewsBookEditor.new(books)
	assert_eq(editor.file_away_inbox(_scratch_dir), [&"mkt_bear_crash_p1"])
	assert_eq(inbox.market_news.size(), 0)
	assert_eq(market.market_news.size(), 1)
	assert_eq(editor.book_path_of(&"mkt_bear_crash_p1"), _scratch_dir.path_join("market.tres"))
	assert_eq(editor.file_away_inbox(_scratch_dir), [] as Array[StringName], "nothing left the second time")


# ----------------------------------------------------------- helpers

func _company(id: StringName, name: String) -> CompanyProfile:
	var company := CompanyProfile.new()
	company.id = id
	company.display_name = name
	company.industry = &"pets"
	return company


func _slots(row: Dictionary, subject: StringName, industry: bool) -> Array[Dictionary]:
	var slots: Array[Dictionary] = []
	var cells: Array = row["cells"]
	for index: int in cells.size():
		slots.append({
			"key": row["key"], "subject": subject, "industry": industry, "cell": index,
			"not_needed": (cells[index] as Dictionary)["state"] == ContentCoverage.State.NOT_NEEDED,
		})
	return slots


func _add(news: NewsContent, line: Resource) -> void:
	if line is MarketNews:
		news.market_news.append(line)
	elif line is IndustryReport:
		news.industry_reports.append(line)
	elif line is CompanyNews:
		news.company_news.append(line)
	elif line is Whisper:
		news.whispers.append(line)


## Loads book text through a file in the scratch folder, as Godot would.
func _load(text: String) -> NewsBook:
	var path: String = _scratch_dir.path_join("book_%d.tres" % Time.get_ticks_usec())
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()
	return ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as NewsBook


## The Coverage tab is the coverage report too (D366): the page data carries
## the report's sums by kind, the chat roles and the chained count, the same
## as the local report's.
func test_the_page_data_carries_the_report() -> void:
	var exporter: GDScript = load("res://tools/news_inbox/export_page_data.gd")
	var library: ContentLibrary = ContentLibrary.load_from()
	library.load_fundamentals()
	var required: Dictionary[StringName, bool] = CoveragePage.read_requirements(CoveragePage.REQUIREMENTS_PATH)
	var coverage: ContentCoverage = ContentCoverage.new(
		library.companies, library.industries, library.news, library.chat, required,
	)
	var page: Dictionary = exporter.data(coverage, library, "now")
	var report: Dictionary = CoveragePage.data(coverage, library.industries, library.all_problems(), "now")
	assert_eq(page["kinds"], report["kinds"])
	assert_eq(page["chat"], report["chat"])
	assert_eq(page["chained"], report["chained"])
	var done: int = 0
	var total: int = 0
	for kind: Dictionary in page["kinds"]:
		if kind["required"]:
			done += kind["done"]
			total += kind["total"]
	assert_eq([done, total], [page["done"], page["required"]])


## Each company carries the paragraph the game's Company tab shows: a shipped
## company's from its stalk, any other's from its profile, word for word.
func test_the_page_data_carries_each_companys_description() -> void:
	var exporter: GDScript = load("res://tools/news_inbox/export_page_data.gd")
	var library: ContentLibrary = ContentLibrary.load_from()
	library.load_fundamentals()
	var coverage: ContentCoverage = ContentCoverage.new(
		library.companies, library.industries, library.news, library.chat,
	)
	var companies: Array = exporter.data(coverage, library, "now")["companies"]
	assert_eq(companies.size(), library.companies.size())
	var shipped: int = 0
	for company: Dictionary in companies:
		var profile: CompanyProfile = library.company_by_id(StringName(company["id"]))
		var stalk: StalkDefinition = library.stalk_by_id(profile.id)
		var expected: String = profile.description
		if stalk != null:
			expected = stalk.description
			shipped += 1
		assert_eq(company["description"], expected, company["id"])
	assert_gt(shipped, 0)
	assert_lt(shipped, companies.size())
