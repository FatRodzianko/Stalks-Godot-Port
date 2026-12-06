extends SceneTree
## Writes `coverage.json`, everything the remote news editor's page shows
## (decisions.md D356): the content coverage page's numbers (`CoveragePage`,
## D346), and for each cell the line `SlotTemplates` would write there; plus
## the placeholder lines and the lines still in the inbox, which the page may
## edit; and the words of every news line, which the page shows read-only
## (D359). Run by the news inbox GitHub workflow after every save and every push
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
		"errors": library.errors,
		"done": totals[0],
		"required": totals[1],
		"companies": companies,
		"industries": industries,
		"global": _rows(coverage.global_rows(), &"", "none", library),
		"items": _editable_items(library),
		"lines": _all_lines(library),
		"owner_fields": _owner_fields(),
	}


static func _rows(rows: Array[Dictionary], subject: StringName, subject_kind: String, library: ContentLibrary) -> Array[Dictionary]:
	var plain: Array[Dictionary] = []
	for row: Dictionary in rows:
		plain.append(_row(row, subject, subject_kind, library))
	return plain


## One row with its subject, and each cell's state and slot.
static func _row(row: Dictionary, subject: StringName, subject_kind: String, library: ContentLibrary) -> Dictionary:
	var key: StringName = row["key"]
	return {
		"label": row["label"],
		"key": String(key),
		"required": row["required"],
		"subject": String(subject),
		"subject_kind": subject_kind,
		"cells": _cells(row["cells"], key, subject, subject_kind == "industry", library),
	}


static func _cells(
	cells: Array, key: StringName, subject: StringName, is_industry: bool, library: ContentLibrary,
) -> Array[Dictionary]:
	var plain: Array[Dictionary] = []
	for index: int in cells.size():
		var cell: Dictionary = cells[index]
		var line: Resource = SlotTemplates.make_line(key, subject, is_industry, index, library.companies)
		plain.append({
			"state": CoveragePage.STATE_NAMES[cell["state"]],
			"ids": cell["ids"],
			"slot": SlotTemplates.describe(line),
		})
	return plain


## The lines the page may edit: placeholders, and lines still in the inbox.
static func _editable_items(library: ContentLibrary) -> Dictionary:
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
		if not placeholder and not NewsInbox.is_inbox(book):
			continue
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


## Every news line's owner fields and book, by id, for the page to show when a
## cell is tapped (D359). Read-only: the page edits only `items`.
static func _all_lines(library: ContentLibrary) -> Dictionary:
	var books: Dictionary[String, NewsBook] = NewsBookEditor.load_books(ContentLibrary.NEWS_DIR)
	var editor: NewsBookEditor = NewsBookEditor.new(books)
	var lines: Dictionary = {}
	for line: Resource in library.news.all_lines():
		var kind: int = NewsKind.of(line)
		if not SlotTemplates.KIND_NAMES.has(kind):
			continue
		var fields: Dictionary = {}
		for field: StringName in NewsRequest.OWNER_FIELDS[kind]:
			fields[String(field)] = line.get(field)
		lines[String(line.get("id"))] = {
			"book": editor.book_path_of(line.get("id")).get_file(),
			"fields": fields,
		}
	return lines


static func _owner_fields() -> Dictionary:
	var fields: Dictionary = {}
	for kind: NewsKind.Value in SlotTemplates.KIND_NAMES:
		var names: Array[String] = []
		for field: StringName in NewsRequest.OWNER_FIELDS[kind]:
			names.append(String(field))
		fields[SlotTemplates.KIND_NAMES[kind]] = names
	return fields
