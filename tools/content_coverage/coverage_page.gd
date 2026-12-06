class_name CoveragePage
extends RefCounted
## Turns a `ContentCoverage` into the page `tools/content_coverage.gd` writes
## (decisions.md D346): the numbers as JSON, put into
## `tools/content_coverage/page_template.html` where its DATA marker is. The
## template holds every word and rule of the layout; this holds none, so the
## page can be restyled without touching the counting.


const TEMPLATE_PATH: String = "res://tools/content_coverage/page_template.html"
const REQUIREMENTS_PATH: String = "res://tools/content_coverage/requirements.cfg"

## The text in the template the data replaces.
const DATA_MARKER: String = "/*DATA*/null"

## Each `ContentCoverage.State` as the page's script names it.
const STATE_NAMES: Dictionary[ContentCoverage.State, String] = {
	ContentCoverage.State.DONE: "done",
	ContentCoverage.State.PLACEHOLDER: "placeholder",
	ContentCoverage.State.GENERIC: "generic",
	ContentCoverage.State.MISSING: "missing",
	ContentCoverage.State.NOT_NEEDED: "not_needed",
}


## Everything the page shows. `errors` are the content library's own
## problems, shown at the top of the page; `generated` is when it was made.
static func data(
	coverage: ContentCoverage,
	industries: Array[IndustryDefinition],
	errors: Array[String],
	generated: String,
) -> Dictionary:
	var companies: Array[Dictionary] = []
	for company: CompanyProfile in coverage.sorted_companies():
		companies.append({
			"id": String(company.id),
			"name": company.display_name,
			"industry": String(company.industry),
			"rows": _plain_rows(coverage.company_rows(company)),
		})
	var industry_entries: Array[Dictionary] = []
	for industry: IndustryDefinition in industries:
		var member_ids: Array[String] = []
		for company: CompanyProfile in coverage.companies_of(industry.id):
			member_ids.append(String(company.id))
		industry_entries.append({
			"id": String(industry.id),
			"name": industry.display_name,
			"companies": member_ids,
			"rows": _plain_rows(coverage.industry_rows(industry)),
		})
	return {
		"generated": generated,
		"errors": errors,
		"chained": coverage.chained_count(),
		"companies": companies,
		"industries": industry_entries,
		"global": _plain_rows(coverage.global_rows()),
		"chat": coverage.chat_roles(),
		"kinds": kinds(coverage, industries),
	}


## The page: `template` with `page_data` put in at its marker. Empty when the
## template has no marker, so a broken template cannot pass for a page.
##
## `<`, `>` and `&` in the data are written as `<` and so on. The data sits
## inside a `<script>`, and a `</script>` in any name would otherwise end it
## there. The report is published beside the phone news page, on the same
## origin as the token that page keeps (decisions.md D362), so it must not be
## a place where text from the repository can become script. Inside a JSON
## string the escape reads back as the same character.
static func render(template: String, page_data: Dictionary) -> String:
	if not template.contains(DATA_MARKER):
		return ""
	var json := JSON.stringify(page_data)
	json = json.replace("<", "\\u003c").replace(">", "\\u003e").replace("&", "\\u0026")
	return template.replace(DATA_MARKER, json)


## The `[required]` section of the requirements file: row key -> counts.
## Empty when the file cannot be read.
static func read_requirements(path: String) -> Dictionary[StringName, bool]:
	var required: Dictionary[StringName, bool] = {}
	var config := ConfigFile.new()
	if config.load(path) != OK:
		return required
	for key: String in config.get_section_keys("required"):
		required[StringName(key)] = bool(config.get_value("required", key, true))
	return required


## The Overall table: each kind of row, summed over every company, industry
## and the rows tied to neither, in the order first met. A Dictionary per kind
## with `label`, `required`, `done` and `total`; desk-trader chat replies last.
## Each company's industry-news row is counted once, on the company, as in
## `ContentCoverage.totals`, so the required kinds add up to it. Summed here,
## not in a page's script, so the local report and the web page's Coverage
## tab show the same numbers (decisions.md D366).
static func kinds(coverage: ContentCoverage, industries: Array[IndustryDefinition]) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for company: CompanyProfile in coverage.sorted_companies():
		rows.append_array(coverage.company_rows(company))
	for industry: IndustryDefinition in industries:
		for row: Dictionary in coverage.industry_rows(industry):
			if row["key"] != ContentCoverage.INDUSTRY_COMPANY_MOVE:
				rows.append(row)
	rows.append_array(coverage.global_rows())
	var by_key: Dictionary[StringName, Dictionary] = {}
	var found: Array[Dictionary] = []
	for row: Dictionary in rows:
		var key: StringName = row["key"]
		if not by_key.has(key):
			var entry: Dictionary = {"label": row["kind"], "required": row["required"], "done": 0, "total": 0}
			by_key[key] = entry
			found.append(entry)
		var counts: Dictionary = by_key[key]
		for cell: Dictionary in row["cells"]:
			if cell["state"] == ContentCoverage.State.NOT_NEEDED:
				continue
			counts["total"] += 1
			if cell["state"] == ContentCoverage.State.DONE:
				counts["done"] += 1
	var chat: Dictionary = {"label": "Desk-trader chat replies", "required": true, "done": 0, "total": 0}
	for role: Dictionary in coverage.chat_roles():
		chat["done"] += role["done"]
		chat["total"] += role["slots"]
	found.append(chat)
	return found


## Rows with each cell's state as a word, so the JSON reads plainly.
static func _plain_rows(rows: Array[Dictionary]) -> Array[Dictionary]:
	var plain: Array[Dictionary] = []
	for row: Dictionary in rows:
		var cells: Array[Dictionary] = []
		for cell: Dictionary in row["cells"]:
			cells.append({"state": STATE_NAMES[cell["state"]], "ids": cell["ids"]})
		plain.append({
			"label": row["label"],
			"key": String(row["key"]),
			"kind": row["kind"],
			"required": row["required"],
			"cells": cells,
		})
	return plain
