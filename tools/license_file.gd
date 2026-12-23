class_name LicenseFile
extends RefCounted
## The text of THIRD_PARTY_LICENSES.txt, the notices that ship beside the game
## (decisions.md D445).
##
## Godot and GodotSteam (MIT) and the Terminus font (SIL Open Font License) all
## ask for their notice to go with every copy. Godot's own text, and that of
## the libraries inside it, is read from the engine, so it matches the version
## the game is exported with. Every export writes it beside the game
## (addons/license_export, D455). The copy in the project folder is for people
## reading the repository: rebuild it after changing the engine or the Steam
## plugin with tools/build_license_file.gd (test_release_files.gd fails until
## you do).

const PATH: String = "res://THIRD_PARTY_LICENSES.txt"
const GODOTSTEAM_LICENSE: String = "res://addons/godotsteam/license.md"
const TERMINUS_LICENSE: String = "res://assets/fonts/Terminus-OFL.txt"
const RULE: String = "================================================================================"


static func build() -> String:
	var parts: PackedStringArray = [
		"Stalks Stalks Stalks: third-party licenses",
		"The game includes the software and font below, each under its own license.",
		_heading("Godot Engine (https://godotengine.org/license)"),
		Engine.get_license_text().strip_edges(),
		_heading("GodotSteam"),
		_read(GODOTSTEAM_LICENSE),
		_heading("Terminus font"),
		_read(TERMINUS_LICENSE),
		_heading("Steamworks"),
		"The Steamworks library (steam_api64.dll) is the property of Valve Corporation\nand is distributed under the Steamworks SDK terms.",
		_heading("Components of Godot Engine"),
		_components(),
		_heading("License texts for the components above"),
		_license_texts(),
	]
	return "\n\n".join(parts) + "\n"


static func _heading(title: String) -> String:
	return "%s\n%s\n%s" % [RULE, title, RULE]


static func _read(path: String) -> String:
	return FileAccess.get_file_as_string(path).replace("\r\n", "\n").strip_edges()


static func _components() -> String:
	var entries: PackedStringArray = []
	for component: Dictionary in Engine.get_copyright_info():
		var lines: PackedStringArray = [str(component["name"])]
		for part: Dictionary in component["parts"]:
			for holder: String in part["copyright"]:
				lines.append("    Copyright (c) %s" % holder)
			lines.append("    License: %s" % part["license"])
		entries.append("\n".join(lines))
	return "\n\n".join(entries)


static func _license_texts() -> String:
	var licenses: Dictionary = Engine.get_license_info()
	var entries: PackedStringArray = []
	for name: String in licenses:
		entries.append("--- %s ---\n\n%s" % [name, str(licenses[name]).strip_edges()])
	return "\n\n".join(entries)
