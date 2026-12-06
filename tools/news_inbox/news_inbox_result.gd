class_name NewsInboxResult
extends RefCounted
## The result of one remote news save, as the page reads it
## (`<work dir>/result.json`, then `results/<request id>.json` on the data
## branch): whether it worked, the line's id and book, and a message to show.
## Shared by `apply_request.gd` and `verify_request.gd`.


## The request id the page chose, kept only if it is safe as a file name.
const REQUEST_ID_PATTERN: String = "^[A-Za-z0-9-]{1,64}$"


## A new result for the request in `json`, at `stage`, not yet ok.
static func start(json: String, stage: String) -> Dictionary:
	var request_id: String = ""
	var parsed: Variant = NewsRequest.quiet_parse(json)
	if parsed is Dictionary:
		var given: String = str((parsed as Dictionary).get("request_id", ""))
		if RegEx.create_from_string(REQUEST_ID_PATTERN).search(given) != null:
			request_id = given
	return {
		"request_id": request_id,
		"ok": false,
		"stage": stage,
		"id": "",
		"book": "",
		"message": "",
	}


static func failed(result: Dictionary, message: String) -> Dictionary:
	result["ok"] = false
	result["message"] = message
	return result


static func read(work: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(work.path_join("result.json")))
	if parsed is Dictionary:
		return parsed
	return start("", "")


static func write(work: String, result: Dictionary) -> void:
	var file: FileAccess = FileAccess.open(work.path_join("result.json"), FileAccess.WRITE)
	if file == null:
		printerr("Could not write the result to %s" % work)
		return
	file.store_string(JSON.stringify(result, "\t"))
	file.close()
