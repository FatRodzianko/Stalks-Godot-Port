class_name NewsFieldChoices
extends RefCounted
## What each dropdown in the News Flow Chart offers: every company, industry
## or trader that exists, read from their files, so a new company appears with
## no code change (docs/news-flow-chart.md §3.4). Used by the tool's details
## panel and by the Inspector's dropdowns alike.
##
## The empty id is offered first wherever leaving the field empty means
## something: **(any)** for an item about whichever company or industry comes
## up, **(none)** for market news that moves nothing.


## One choice: the id saved in the file, and what the dropdown shows.
class Choice:
	extends RefCounted
	var id: StringName
	var label: String

	func _init(choice_id: StringName, choice_label: String) -> void:
		id = choice_id
		label = choice_label


## The fields that get a dropdown, by kind.
const FIELDS: Dictionary[NewsKind.Value, Array] = {
	NewsKind.Value.MARKET: [&"target_company", &"target_industry"],
	NewsKind.Value.INDUSTRY: [&"industry_id"],
	NewsKind.Value.COMPANY: [&"company_id", &"industry_id"],
	NewsKind.Value.WHISPER: [&"subject", &"subject_industry"],
	NewsKind.Value.CHATTER: [&"npc_id"],
}

## **One dropdown for two fields** (D243). In the tool's details panel a
## company field also offers "Any Energy company" and so on, which sets the
## industry field beside it instead: company news's `company_id` with its
## `industry_id`, a company whisper's `subject` with its `subject_industry`.
## The panel then hides the industry field. The Inspector shows both fields
## as they are.
const MERGED_INTO: Dictionary[NewsKind.Value, Array] = {
	NewsKind.Value.COMPANY: [&"company_id", &"industry_id"],
	NewsKind.Value.WHISPER: [&"subject", &"subject_industry"],
}

## What a merged entry's id starts with: `in:energy` is "any company of energy".
const ANY_OF_PREFIX: String = "in:"

## The field holding a line's movement conditions (D302). The details panel
## edits it as a list of rows; the Inspector leaves it to Godot's own editor.
const CONDITIONS_FIELD: StringName = &"move_conditions"

## The ids of a movement condition's target dropdown: "its own" and "its
## industry" as they are, an industry or company as `industry:<id>` and
## `company:<id>`, so an industry and a company with one id stay apart.
const ITS_SUBJECT_CHOICE: StringName = &"its"
const ITS_INDUSTRY_CHOICE: StringName = &"its_industry"
const INDUSTRY_PREFIX: String = "industry:"
const COMPANY_PREFIX: String = "company:"


## True when `field` of `line` is one of the dropdown fields.
static func has_choices(line: Resource, field: StringName) -> bool:
	var kind: int = NewsKind.of(line)
	if kind < 0:
		return false
	return FIELDS[kind].has(field)


## The choices for `field` of `line`, from `library`'s companies, industries
## and traders. A whisper's subject lists industries for an industry whisper
## and companies otherwise. Empty for a field with no dropdown. With `merged`
## (the details panel), a company field also lists "Any <industry> company"
## for each industry, between (any) and the companies (`MERGED_INTO`).
static func choices_for(line: Resource, field: StringName, library: ContentLibrary, merged: bool = false) -> Array[Choice]:
	var choices: Array[Choice] = []
	if not has_choices(line, field):
		return choices
	match field:
		&"target_company":
			choices.append(Choice.new(&"", "(none)"))
			_add_companies(choices, library)
		&"target_industry":
			choices.append(Choice.new(&"", "(none)"))
			_add_industries(choices, library)
		&"industry_id":
			choices.append(Choice.new(&"", "(any)"))
			_add_industries(choices, library)
		&"company_id":
			choices.append(Choice.new(&"", "(any)"))
			if merged:
				_add_any_of(choices, library)
			_add_companies(choices, library)
		&"subject":
			choices.append(Choice.new(&"", "(any)"))
			var whisper: Whisper = line as Whisper
			if whisper.about == NewsBands.Subject.INDUSTRY:
				_add_industries(choices, library)
			else:
				if merged:
					_add_any_of(choices, library)
				_add_companies(choices, library)
		&"subject_industry":
			choices.append(Choice.new(&"", "(any)"))
			_add_industries(choices, library)
		&"npc_id":
			choices.append(Choice.new(&"", "(every trader of the strategy)"))
			for trader: NpcTraderDefinition in library.traders:
				choices.append(Choice.new(trader.id, _label(trader.display_name, trader.id)))
	return choices


## What a movement condition's target dropdown offers (D302): its own subject,
## its industry, then every industry, then every company.
static func condition_target_choices(library: ContentLibrary) -> Array[Choice]:
	var choices: Array[Choice] = [
		Choice.new(ITS_SUBJECT_CHOICE, "Its own subject"),
		Choice.new(ITS_INDUSTRY_CHOICE, "Its own industry"),
	]
	for industry: IndustryDefinition in library.industries:
		choices.append(Choice.new(StringName(INDUSTRY_PREFIX + String(industry.id)), "Industry: %s" % _label(industry.display_name, industry.id)))
	for company: CompanyProfile in library.companies:
		choices.append(Choice.new(StringName(COMPANY_PREFIX + String(company.id)), "Company: %s" % _label(company.display_name, company.id)))
	return choices


## The target dropdown's id for `condition`. Read with `get`: in the editor a
## condition is a placeholder (D224, D300).
static func condition_choice(condition: Resource) -> StringName:
	var id: String = str(condition.get(&"target_id"))
	match condition.get(&"target"):
		MoveCondition.Target.ITS_SUBJECT:
			return ITS_SUBJECT_CHOICE
		MoveCondition.Target.ITS_INDUSTRY:
			return ITS_INDUSTRY_CHOICE
		MoveCondition.Target.COMPANY:
			return StringName(COMPANY_PREFIX + id)
	return StringName(INDUSTRY_PREFIX + id)


## A new movement condition for the dropdown id `choice` and the moves `bits`.
## Always a new one: an edit never changes a condition in place, so undo can
## hand the old list back as it was.
static func make_condition(choice: StringName, bits: int) -> MoveCondition:
	var condition: MoveCondition = MoveCondition.new()
	var text: String = String(choice)
	var target: MoveCondition.Target = MoveCondition.Target.INDUSTRY
	var id: String = ""
	if choice == ITS_SUBJECT_CHOICE:
		target = MoveCondition.Target.ITS_SUBJECT
	elif choice == ITS_INDUSTRY_CHOICE:
		target = MoveCondition.Target.ITS_INDUSTRY
	elif text.begins_with(COMPANY_PREFIX):
		target = MoveCondition.Target.COMPANY
		id = text.trim_prefix(COMPANY_PREFIX)
	else:
		id = text.trim_prefix(INDUSTRY_PREFIX)
	condition.set(&"target", target)
	condition.set(&"target_id", StringName(id))
	condition.set(&"moves", bits)
	return condition


## The ids `line` could require: every other item, sorted. Items it already
## requires are left in; the picker shows them as chosen.
static func requires_choices(line: Resource, graph: NewsGraph) -> Array[StringName]:
	var ids: Array[StringName] = []
	for id: StringName in graph.ids():
		if id != line.get("id"):
			ids.append(id)
	return ids


## The ids `line` could be made to require without making a loop: every
## other item that does not already wait for `line`, sorted. What the
## Inspector's requires picker offers, since it has nowhere to say why an id
## was refused.
static func requires_choices_without_loops(line: Resource, graph: NewsGraph) -> Array[StringName]:
	var own_id: StringName = line.get("id")
	var ids: Array[StringName] = []
	for id: StringName in requires_choices(line, graph):
		if not graph.has(own_id) or not graph.would_loop(id, own_id):
			ids.append(id)
	return ids


## The ids `line` could be made to require in the same year (D244): every
## item of a kind drawn before it in a year that does not already wait for
## it, sorted. Items it already requires are left in. Empty for a kind that
## cannot follow. Both the details panel and the Inspector offer only these,
## so a refused link is never offered.
static func same_year_choices(line: Resource, graph: NewsGraph) -> Array[StringName]:
	var own_id: StringName = line.get("id")
	var ids: Array[StringName] = []
	if not SameYearRules.can_follow(line):
		return ids
	for id: StringName in graph.ids():
		if id == own_id or not SameYearRules.may_lead(graph.line(id), line):
			continue
		if graph.has(own_id) and graph.would_loop(id, own_id):
			continue
		ids.append(id)
	return ids


## The field the details panel hides because `field`'s dropdown sets it, or
## empty: company news's `industry_id`, a company whisper's `subject_industry`.
static func merged_partner(line: Resource, field: StringName) -> StringName:
	var kind: int = NewsKind.of(line)
	if not MERGED_INTO.has(kind) or MERGED_INTO[kind][0] != field:
		return &""
	if kind == NewsKind.Value.WHISPER and line.get("about") == NewsBands.Subject.INDUSTRY:
		return &""
	return MERGED_INTO[kind][1]


## The fields the details panel does not show on their own.
static func merged_away(line: Resource) -> Array[StringName]:
	var hidden: Array[StringName] = []
	var kind: int = NewsKind.of(line)
	if MERGED_INTO.has(kind):
		hidden.append(MERGED_INTO[kind][1])
	return hidden


## What a merged dropdown shows as chosen: `in:energy` when the company is
## empty and the industry beside it is set; otherwise the field's own value.
static func shown_value(line: Resource, field: StringName) -> StringName:
	var own: StringName = StringName(str(line.get(field)))
	var partner: StringName = merged_partner(line, field)
	if own.is_empty() and not partner.is_empty():
		var industry: StringName = StringName(str(line.get(partner)))
		if not industry.is_empty():
			return StringName(ANY_OF_PREFIX + String(industry))
	return own


## The fields to set, and to what, when `field` is set to `value` in the
## details panel: a merged entry sets the industry and clears the company,
## any other entry the other way round. Making a whisper about an industry
## clears its "any company of" (D243).
static func fields_to_set(line: Resource, field: StringName, value: Variant) -> Dictionary[StringName, Variant]:
	var changes: Dictionary[StringName, Variant] = {}
	var partner: StringName = merged_partner(line, field)
	if partner.is_empty():
		changes[field] = value
		if NewsKind.of(line) == NewsKind.Value.WHISPER and field == &"about" and value == NewsBands.Subject.INDUSTRY:
			changes[&"subject_industry"] = &""
		return changes
	var text: String = str(value)
	if text.begins_with(ANY_OF_PREFIX):
		changes[field] = &""
		changes[partner] = StringName(text.trim_prefix(ANY_OF_PREFIX))
	else:
		changes[field] = value
		changes[partner] = &""
	return changes


static func _add_any_of(choices: Array[Choice], library: ContentLibrary) -> void:
	for industry: IndustryDefinition in library.industries:
		var name: String = industry.display_name
		if name.is_empty():
			name = String(industry.id)
		choices.append(Choice.new(StringName(ANY_OF_PREFIX + String(industry.id)), "Any %s company (%s)" % [name, industry.id]))


static func _add_companies(choices: Array[Choice], library: ContentLibrary) -> void:
	for company: CompanyProfile in library.companies:
		choices.append(Choice.new(company.id, _label(company.display_name, company.id)))


static func _add_industries(choices: Array[Choice], library: ContentLibrary) -> void:
	for industry: IndustryDefinition in library.industries:
		choices.append(Choice.new(industry.id, _label(industry.display_name, industry.id)))


## "Stryker Industries (stryker)": the name a person knows, and the id the file
## holds, so the two can be matched up in a text editor.
static func _label(display_name: String, id: StringName) -> String:
	if display_name.is_empty():
		return String(id)
	return "%s (%s)" % [display_name, id]



## A library holding only the companies, industries and traders, read from
## their files and sorted by id, with no method of theirs called and nothing
## validated. What the dropdowns need, and what the editor can load: there,
## every one of them is a placeholder (decisions.md D224), and
## `ContentLibrary.load_fundamentals` would fail.
static func library_from_files(
	companies_dir: String = ContentLibrary.COMPANIES_DIR,
	industries_dir: String = ContentLibrary.INDUSTRIES_DIR,
	traders_dir: String = ContentLibrary.TRADERS_DIR,
) -> ContentLibrary:
	var library: ContentLibrary = ContentLibrary.new()
	for resource: Resource in _load_dir(companies_dir):
		if resource is CompanyProfile:
			library.companies.append(resource)
	for resource: Resource in _load_dir(industries_dir):
		if resource is IndustryDefinition:
			library.industries.append(resource)
	for resource: Resource in _load_dir(traders_dir):
		if resource is NpcTraderDefinition:
			library.traders.append(resource)
	library.companies.sort_custom(_by_id)
	library.industries.sort_custom(_by_id)
	library.traders.sort_custom(_by_id)
	return library


static func _load_dir(dir_path: String) -> Array[Resource]:
	var loaded: Array[Resource] = []
	var names: Array[String] = []
	names.assign(DirAccess.get_files_at(dir_path))
	names.sort()
	for file_name: String in names:
		var usable: String = file_name.trim_suffix(".remap")
		if not usable.ends_with(".tres"):
			continue
		var resource: Resource = load("%s/%s" % [dir_path, usable])
		if resource != null:
			loaded.append(resource)
	return loaded


static func _by_id(a: Resource, b: Resource) -> bool:
	return String(a.get("id")) < String(b.get("id"))
