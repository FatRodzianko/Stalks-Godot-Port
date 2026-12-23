@tool
extends EditorPlugin
## Makes every export write THIRD_PARTY_LICENSES.txt beside the game, so the
## license notices ship with every build without a manual step (decisions.md
## D455, D445).
##
## Switched on in `project.godot` under `[editor_plugins]` (the editor's
## **Project > Project Settings > Plugins** shows it). Runs for an export from
## the editor's **Project > Export** window and for a command-line
## `--export-release` / `--export-debug` alike. Editor-only, like the News Flow
## Chart: no `class_name`, and the addon is left out of exports.

const LicenseExporter: GDScript = preload("res://addons/license_export/license_exporter.gd")

var _exporter: EditorExportPlugin = null


func _enter_tree() -> void:
	_exporter = LicenseExporter.new()
	add_export_plugin(_exporter)


func _exit_tree() -> void:
	remove_export_plugin(_exporter)
	_exporter = null
