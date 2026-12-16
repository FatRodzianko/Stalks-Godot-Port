extends SceneTree
## Writes `coverage.json`, everything the remote news editor's page shows
## (decisions.md D356): the content coverage page's numbers (`CoveragePage`,
## D346), and for each cell the line `SlotTemplates` would write there; plus
## every news line the page may show and edit, with its fields and book
## (D359, D360). Run by the news inbox GitHub workflow after every save and every push
## that touches the content:
##
##     <godot> --headless --path . --script res://tools/news_inbox/export_page_data.gd -- <file>
##
## The page counts nothing itself: every state here comes from
## `ContentCoverage`, as on the coverage page.


func _initialize() -> void:
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	if arguments.is_empty():
		printerr("Give the file to write after --.")
		quit(2)
		return
	var library: ContentLibrary = ContentLibrary.load_from()
	library.load_fundamentals()
	var required: Dictionary[StringName, bool] = CoveragePage.read_requirements(CoveragePage.REQUIREMENTS_PATH)
	var coverage: ContentCoverage = ContentCoverage.new(
		library.companies, library.industries, library.news, library.chat, required,
	)
	var page: Dictionary = data(coverage, library, Time.get_datetime_string_from_system(true, true) + " UTC")
	var file: FileAccess = FileAccess.open(arguments[0], FileAccess.WRITE)
	if file == null:
		printerr("Cannot write %s" % arguments[0])
		quit(1)
		return
	file.store_string(JSON.stringify(page))
	file.close()
	var totals: Array[int] = coverage.totals()
	print("Page data: %d of %d required slots written." % [totals[0], totals[1]])
	quit(0)


## Everything the page shows.
static func data(coverage: ContentCoverage, library: ContentLibrary, generated: String) -> Dictionary:
	var companies: Array[Dictionary] = []
	for company: CompanyProfile in coverage.sorted_companies():
		companies.append({
			"id": String(company.id),
			"name": company.display_name,
			"industry": String(company.industry),
			"description": description_of(company, library),
			"rows": _rows(coverage.company_rows(company), company.id, "company", library),
		})
	var industries: Array[Dictionary] = []
	for industry: IndustryDefinition in library.industries:
		var members: Array[String] = []
		for company: CompanyProfile in coverage.companies_of(industry.id):
			members.append(String(company.id))
		# Each "Industry news · <company> move" row is that company's slot, in
		# the order `companies_of` lists them.
		var rows: Array[Dictionary] = []
		var member: int = 0
		for row: Dictionary in coverage.industry_rows(industry):
			if row["key"] == ContentCoverage.INDUSTRY_COMPANY_MOVE and member < members.size():
				rows.append(_row(row, StringName(members[member]), "company", library))
				member += 1
			else:
				rows.append(_row(row, industry.id, "industry", library))
		industries.append({
			"id": String(industry.id),
			"name": industry.display_name,
			"companies": members,
			"rows": rows,
		})
	var totals: Array[int] = coverage.totals()
	return {
		"generated": generated,
		"errors": library.all_problems(),
		"done": totals[0],
		"required": totals[1],
		# The coverage report's own sections, shown in the Coverage tab (D366).
		"kinds": CoveragePage.kinds(coverage, library.industries),
		"chat": coverage.chat_roles(),
		# Every kind of chat reply with its help, for the Chat tab (D441).
		"chat_page": ChatPageData.data(coverage, library),
		"chained": coverage.chained_count(),
		"companies": companies,
		"industries": industries,
		"global": _rows(coverage.global_rows(), &"", "none", library),
		"items": _items(library),
		"owner_fields": _owner_fields(),
	}


## The paragraph the game's Company tab shows for this company: a company the
## base game ships takes its stalk's, any other its profile's, as
## `EarningsMarket.new_game_state` does. The page shows it as written.
static func description_of(company: CompanyProfile, library: ContentLibrary) -> String:
	var definition: StalkDefinition = library.stalk_by_id(company.id)
	if definition == null:
		definition = EarningsMarket.definition_for(company)
	return definition.description


static func _rows(rows: Array[Dictionary], subject: StringName, subject_kind: String, library: ContentLibrary) -> Array[Dictionary]:
	var by_key: Dictionary[StringName, Dictionary] = {}
	for row: Dictionary in rows:
		by_key[row["key"]] = row
	var plain: Array[Dictionary] = []
	for row: Dictionary in rows:
		plain.append(_row(row, subject, subject_kind, library, by_key))
	return plain


## One row with its subject, and each cell's state and slot.
## `siblings` are the subject's other rows by key, for the market cell beside a
## paired cell.
static func _row(
	row: Dictionary, subject: StringName, subject_kind: String, library: ContentLibrary,
	siblings: Dictionary[StringName, Dictionary] = {},
) -> Dictionary:
	var key: StringName = row["key"]
	return {
		"label": row["label"],
		"key": String(key),
		"required": row["required"],
		"subject": String(subject),
		"subject_kind": subject_kind,
		"cells": _cells(row["cells"], key, subject, subject_kind == "industry", library, siblings),
	}


## A paired cell also lists `pairs`, the market lines a new line there may go
## with (D361); its slot is described without the link, which the page adds.
static func _cells(
	cells: Array, key: StringName, subject: StringName, is_industry: bool, library: ContentLibrary,
	siblings: Dictionary[StringName, Dictionary] = {},
) -> Array[Dictionary]:
	var plain: Array[Dictionary] = []
	var market_row: StringName = SlotTemplates.market_row_of(key)
	for index: int in cells.size():
		var cell: Dictionary = cells[index]
		var pairs: Array[String] = []
		if not market_row.is_empty() and siblings.has(market_row) and not is_industry:
			var market_cell: Dictionary = siblings[market_row]["cells"][index]
			pairs = SlotTemplates.pair_candidates(library.news, market_cell["ids"], subject)
		var pair: StringName = &""
		if not pairs.is_empty():
			pair = StringName(pairs[0])
		var line: Resource = SlotTemplates.make_line(key, subject, is_industry, index, library.companies, pair)
		if line is CompanyNews:
			(line as CompanyNews).requires_same_year = []
		var shown: Dictionary = {
			"state": CoveragePage.STATE_NAMES[cell["state"]],
			"ids": cell["ids"],
			"slot": SlotTemplates.describe(line),
		}
		if not market_row.is_empty():
			shown["pairs"] = pairs
		plain.append(shown)
	return plain


## Every news line of a kind the page writes, by id: what it shows when a cell
## is tapped, and what an edit starts from (D359, D360).
static func _items(library: ContentLibrary) -> Dictionary:
	var books: Dictionary[String, NewsBook] = NewsBookEditor.load_books(ContentLibrary.NEWS_DIR)
	var editor: NewsBookEditor = NewsBookEditor.new(books)
	var items: Dictionary = {}
	for line: Resource in library.news.all_lines():
		var kind: int = NewsKind.of(line)
		if not SlotTemplates.KIND_NAMES.has(kind):
			continue
		var id: StringName = line.get("id")
		var book: String = editor.book_path_of(id)
		var placeholder: bool = ContentCoverage.is_placeholder(ContentCoverage.words_of(line))
		var fields: Dictionary = {}
		for field: StringName in NewsRequest.OWNER_FIELDS[kind]:
			fields[String(field)] = line.get(field)
		items[String(id)] = {
			"kind": SlotTemplates.KIND_NAMES[kind],
			"book": book.get_file(),
			"placeholder": placeholder,
			"fixed": NewsItemSummary.conditions(line),
			"tokens": SlotTemplates.tokens_for(line),
			"fields": fields,
		}
	return items


static func _owner_fields() -> Dictionary:
	var fields: Dictionary = {}
	for kind: NewsKind.Value in SlotTemplates.KIND_NAMES:
		var names: Array[String] = []
		for field: StringName in NewsRequest.OWNER_FIELDS[kind]:
			names.append(String(field))
		fields[SlotTemplates.KIND_NAMES[kind]] = names
	return fields
