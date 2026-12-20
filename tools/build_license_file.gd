extends SceneTree
## Writes THIRD_PARTY_LICENSES.txt in the project folder (decisions.md D445).
## Run it after changing the Godot version, the Steam plugin or the font:
##
##     <godot> --headless --path . --script res://tools/build_license_file.gd


func _initialize() -> void:
	var file: FileAccess = FileAccess.open(LicenseFile.PATH, FileAccess.WRITE)
	if file == null:
		printerr("Cannot write %s" % LicenseFile.PATH)
		quit(1)
		return
	file.store_string(LicenseFile.build())
	file.close()
	print("Wrote %s" % LicenseFile.PATH)
	quit()
