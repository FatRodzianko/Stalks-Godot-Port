@tool
extends EditorExportPlugin
## The export hook behind `plugin.gd`. When an export finishes, it writes the
## license notices into the folder the game was exported to, built fresh from
## `LicenseFile.build()` - the same text as the copy in the project folder, so
## it can never be stale after an engine or plugin update (D455).

const FILE_NAME: String = "THIRD_PARTY_LICENSES.txt"

var _export_folder: String = ""
var _text: String = ""


func _get_name() -> String:
	return "LicenseExport"


func _export_begin(_features: PackedStringArray, _is_debug: bool, path: String, _flags: int) -> void:
	_export_folder = path.get_base_dir()
	# Built here, at the start, and only written at the end: building it at
	# the end left engine resources reported as leaked when a command-line
	# export quit.
	_text = LicenseFile.build()


func _export_end() -> void:
	if _export_folder.is_empty():
		return
	var target: String = _export_folder.path_join(FILE_NAME)
	var file: FileAccess = FileAccess.open(target, FileAccess.WRITE)
	if file == null:
		push_error("Could not write the license notices to %s." % target)
		return
	file.store_string(_text)
	file.close()
	print("Wrote %s" % target)
	_export_folder = ""
	_text = ""
