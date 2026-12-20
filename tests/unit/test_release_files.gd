extends GutTest
## What a released build has to carry besides the game: the license notices and
## a version number (decisions.md D445).

const MainMenuScene: PackedScene = preload("res://src/ui/screens/main_menu/main_menu.tscn")


## A new engine or Steam plugin changes the notices. Rebuild the file with
## tools/build_license_file.gd when this fails.
func test_the_license_file_matches_the_engine_and_addons() -> void:
	var saved: String = FileAccess.get_file_as_string(LicenseFile.PATH).replace("\r\n", "\n")

	assert_true(saved == LicenseFile.build(), "run tools/build_license_file.gd")


func test_the_license_file_names_each_license_owner() -> void:
	var text: String = LicenseFile.build()

	for owner_name: String in ["Juan Linietsky", "GP Garcia", "Dimitar Toshkov Zhekov", "FreeType"]:
		assert_string_contains(text, owner_name)


## Windows takes a version as numbers and dots only, and the export reads this.
func test_the_version_is_one_windows_accepts() -> void:
	var version: String = ProjectSettings.get_setting("application/config/version", "")

	assert_not_null(RegEx.create_from_string("^\\d+\\.\\d+\\.\\d+$").search(version), version)


func test_the_title_screen_shows_the_version() -> void:
	var menu: MainMenu = MainMenuScene.instantiate()
	add_child_autofree(menu)

	var shown: String = (menu.get_node("%VersionLabel") as Label).text
	assert_eq(shown, "v%s" % ProjectSettings.get_setting("application/config/version"))
