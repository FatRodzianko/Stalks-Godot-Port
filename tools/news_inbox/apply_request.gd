extends SceneTree
## Step 1 of a remote news save (decisions.md D356): builds the line a request
## asks for and writes it into its book, as text. Run by the news inbox GitHub
## workflow, never by hand in normal use:
##
##     <godot> --headless --path . --script res://tools/news_inbox/apply_request.gd -- <work dir>
##
## Reads `<work dir>/request.json`. Writes `<work dir>/state.json`, what
## `verify_request.gd` compares against, and `<work dir>/result.json`, what
## the page shows. Exits 0 when the book was written, 1 when not; the result
## says why.
##
## The rules come from the game's own classes: the slot's fields from
## `SlotTemplates`, the id from `NewsIdMaker`, the text from
## `NewsBookTextWriter`. Nothing here decides a rule of its own.


func _initialize() -> void:
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	if arguments.is_empty():
		printerr("Give the work folder after --.")
		quit(2)
		return
	var work: String = arguments[0]
	var result: Dictionary = _run(work)
	NewsInboxResult.write(work, result)
	print(result["message"])
	quit(0 if result["ok"] else 1)


func _run(work: String) -> Dictionary:
	# A state file left by an earlier save must never be checked against this one.
	DirAccess.remove_absolute(work.path_join("state.json"))
	var json: String = FileAccess.get_file_as_string(work.path_join("request.json"))
	var result: Dictionary = NewsInboxResult.start(json, "apply")
	var request: NewsRequest = NewsRequest.parse(json)
	if not request.error.is_empty():
		return NewsInboxResult.failed(result, request.error)

	var library: ContentLibrary = ContentLibrary.load_from()
	library.load_fundamentals()
	var taken: Array[StringName] = library.retired_news_ids.duplicate()
	for line: Resource in library.news.all_lines():
		taken.append(line.get("id"))

	var line: Resource = null
	var book_path: String = NewsInbox.BOOK_PATH
	var changed: Dictionary = {}
	if request.action == NewsRequest.ADD:
		if not _is_known_subject(request, library):
			return NewsInboxResult.failed(result, "There is no company or industry %s." % request.subject)
		line = SlotTemplates.make_line(request.row, request.subject, request.subject_is_industry, request.cell, library.companies)
		if line == null:
			return NewsInboxResult.failed(result, "That cell is not written from here. Use the News Flow tab in the editor.")
		var refusal: String = request.apply_to(line)
		if not refusal.is_empty():
			return NewsInboxResult.failed(result, refusal)
		line.set("id", NewsIdMaker.next_id(line, taken, NewsInbox.ID_MARKER))
	else:
		var books: Dictionary[String, NewsBook] = NewsBookEditor.load_books(ContentLibrary.NEWS_DIR)
		var editor: NewsBookEditor = NewsBookEditor.new(books)
		line = editor.find(request.id)
		if line == null:
			return NewsInboxResult.failed(result, "There is no news line %s." % request.id)
		book_path = editor.book_path_of(request.id)
		var placeholder: bool = ContentCoverage.is_placeholder(ContentCoverage.words_of(line))
		if not NewsInbox.is_inbox(book_path) and not placeholder:
			return NewsInboxResult.failed(result, "Only placeholders and lines still in the inbox are edited from here. Edit %s in the editor." % request.id)
		for key: Variant in request.fields:
			changed[StringName(str(key))] = true
		var refusal: String = request.apply_to(line)
		if not refusal.is_empty():
			return NewsInboxResult.failed(result, refusal)

	var file_path: String = ProjectSettings.globalize_path(book_path)
	var before: String = FileAccess.get_file_as_string(book_path)
	var written: Dictionary
	if request.action == NewsRequest.ADD:
		written = NewsBookTextWriter.append_line(before, line)
	else:
		var values: Dictionary = {}
		for field: StringName in changed:
			values[field] = line.get(field)
		written = NewsBookTextWriter.set_fields(before, request.id, values, line)
	if not String(written[NewsBookTextWriter.ERROR]).is_empty():
		return NewsInboxResult.failed(result, written[NewsBookTextWriter.ERROR])
	# The last check before anything is written: whatever went wrong above, a
	# book with a section that is not plain news is never put on disk, so no
	# later step loads it (D358).
	var unsafe: String = NewsBookTextWriter.unsafe_reason(written[NewsBookTextWriter.TEXT])
	if not unsafe.is_empty():
		return NewsInboxResult.failed(result, unsafe)

	var state: Dictionary = {
		"errors": library.errors,
		"lines": NewsSnapshot.of(library.news),
		"id": String(line.get("id")),
		"expected": NewsSnapshot.line_text(line),
		"book": book_path,
		"action": request.action,
		"row": String(request.row),
		"subject": String(request.subject),
		"subject_is_industry": request.subject_is_industry,
		"cell": request.cell,
	}
	var state_file: FileAccess = FileAccess.open(work.path_join("state.json"), FileAccess.WRITE)
	state_file.store_string(JSON.stringify(state, "\t"))
	state_file.close()

	var book_file: FileAccess = FileAccess.open(file_path, FileAccess.WRITE)
	if book_file == null:
		return NewsInboxResult.failed(result, "Could not write %s." % book_path)
	book_file.store_string(written[NewsBookTextWriter.TEXT])
	book_file.close()
	result["id"] = String(line.get("id"))
	result["book"] = book_path.get_file()
	result["ok"] = true
	result["message"] = "Wrote %s to %s." % [line.get("id"), book_path.get_file()]
	return result


## True when the request's subject is a company or industry of the content, of
## the kind it says, or empty for the rows that belong to none (the generic
## squeeze whispers).
func _is_known_subject(request: NewsRequest, library: ContentLibrary) -> bool:
	var global: bool = request.row in [ContentCoverage.SQUEEZE_WHISPER, ContentCoverage.SQUEEZE_ENDS_WHISPER]
	if global:
		return request.subject.is_empty()
	if request.subject_is_industry:
		for industry: IndustryDefinition in library.industries:
			if industry.id == request.subject:
				return true
		return false
	for company: CompanyProfile in library.companies:
		if company.id == request.subject:
			return true
	return false
