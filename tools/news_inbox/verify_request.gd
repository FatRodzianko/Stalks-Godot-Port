extends SceneTree
## Step 2 of a remote news save (decisions.md D356): checks what
## `apply_request.gd` wrote, in a Godot process of its own so every file is
## read fresh from disk. Run by the news inbox GitHub workflow:
##
##     <godot> --headless --path . --script res://tools/news_inbox/verify_request.gd -- <work dir>
##
## The change is kept only if all of these hold. The workflow commits nothing
## otherwise:
## 1. the content validator reports no error it did not report before;
## 2. the line reloads with exactly the fields that were meant;
## 3. every other news line and chat reply is exactly as it was, and no other line appeared;
## 4. for an add, the coverage cell it was written for now reads DONE; for an
##    edit, the line no longer holds placeholder text. For a chat reply, its
##    kind of reply now counts as written (D441).
## Updates `<work dir>/result.json`. Exits 0 when all hold, 1 when not.


func _initialize() -> void:
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	if arguments.is_empty():
		printerr("Give the work folder after --.")
		quit(2)
		return
	var work: String = arguments[0]
	var result: Dictionary = NewsInboxResult.read(work)
	if result["ok"] != true or String(result["id"]).is_empty():
		print("Nothing to check: the line was not written.")
		quit(1)
		return
	result["stage"] = "verify"
	var problem: String = _check(work)
	if problem.is_empty():
		result["ok"] = true
		result["message"] = "Checked: %s is in %s and fills its slot." % [result["id"], result["book"]]
	else:
		NewsInboxResult.failed(result, problem)
	NewsInboxResult.write(work, result)
	print(result["message"])
	quit(0 if problem.is_empty() else 1)


func _check(work: String) -> String:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(work.path_join("state.json")))
	if not parsed is Dictionary:
		return "The save's state file is missing."
	var state: Dictionary = parsed
	var library: ContentLibrary = ContentLibrary.load_from()
	library.load_fundamentals()

	var errors_before: Array = state["errors"]
	for error: String in library.all_problems():
		if not errors_before.has(error):
			return error

	# The line's name in the snapshot: its id, marked for a chat reply.
	var target: String = state["key"]
	var before: Dictionary = state["lines"]
	var after: Dictionary[String, String] = NewsSnapshot.of_library(library)
	if not after.has(target):
		return "%s did not load back from %s." % [target, String(state["book"]).get_file()]
	if after[target] != state["expected"]:
		return "%s loaded back with different fields from those written." % target
	for id: String in after:
		if id == target:
			continue
		if not before.has(id):
			return "%s appeared, but only %s was written." % [id, target]
		if before[id] != after[id]:
			return "%s changed, but only %s was written." % [id, target]
	for id: String in before:
		if not after.has(id):
			return "%s disappeared." % id

	if state.has("chat"):
		return _chat_problem(library, state["id"])
	var line: Resource = null
	for each: Resource in library.news.all_lines():
		if String(each.get("id")) == target:
			line = each
	if ContentCoverage.is_placeholder(ContentCoverage.words_of(line)):
		return "%s still reads as a placeholder, so it fills no slot." % target
	if state["action"] != NewsRequest.ADD:
		return ""
	return _cell_problem(library, state, target)


## Empty when the chat reply `id` holds the owner's words and its kind of reply
## counts as written. A reply with conditions is an extra that fills no slot
## (D368), so only its words are checked.
func _chat_problem(library: ContentLibrary, id: String) -> String:
	var coverage: ContentCoverage = ContentCoverage.new(
		library.companies, library.industries, library.news, library.chat,
	)
	for line: NpcChatLine in library.chat.lines:
		if String(line.id) != id:
			continue
		if ContentCoverage.is_placeholder(line.text):
			return "%s still reads as a placeholder." % id
		if line.conditions.is_empty() and not coverage.is_chat_written(line.topic, line.strategy, line.case):
			return "%s was written, but the coverage page does not count it." % id
		return ""
	return "%s did not load back." % id


## Empty when the cell the line was written for now reads DONE.
func _cell_problem(library: ContentLibrary, state: Dictionary, target: String) -> String:
	var required: Dictionary[StringName, bool] = CoveragePage.read_requirements(CoveragePage.REQUIREMENTS_PATH)
	var coverage: ContentCoverage = ContentCoverage.new(
		library.companies, library.industries, library.news, library.chat, required,
	)
	var row_key: StringName = StringName(state["row"])
	var subject: StringName = StringName(state["subject"])
	var rows: Array[Dictionary] = []
	if row_key == ContentCoverage.SQUEEZE_WHISPER or row_key == ContentCoverage.SQUEEZE_ENDS_WHISPER:
		rows = coverage.global_rows()
	elif state["subject_is_industry"]:
		for industry: IndustryDefinition in library.industries:
			if industry.id == subject:
				rows = coverage.industry_rows(industry)
	else:
		for company: CompanyProfile in library.companies:
			if company.id == subject:
				rows = coverage.company_rows(company)
	# The generic squeeze rows fill their numbered cells in id order, so a new
	# line may land in any of them; every other row's line fills its own cell.
	var any_cell: bool = row_key == ContentCoverage.SQUEEZE_WHISPER or row_key == ContentCoverage.SQUEEZE_ENDS_WHISPER
	var wanted: int = int(state["cell"])
	for row: Dictionary in rows:
		if row["key"] != row_key:
			continue
		var cells: Array = row["cells"]
		for index: int in cells.size():
			var cell: Dictionary = cells[index]
			if not any_cell and index != wanted:
				continue
			if cell["state"] == ContentCoverage.State.DONE and (cell["ids"] as Array).has(target):
				return ""
	return "%s was written, but the coverage page does not count it in the cell it was meant for." % target
