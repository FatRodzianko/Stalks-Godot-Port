class_name ConfigValues
extends RefCounted
## Reads one value from a `ConfigFile` as the type it should be, or a default.
##
## **Why this exists.** The settings file and the last-match file are meant to
## be readable and correctable by hand (`UserSettings.load_from`), so a value
## can be anything a person typed. They were read with `int(...)` and
## `bool(...)`, and Godot has no `bool` made from a String, nor an `int` made
## from an Array: `fullscreen = "false"` stopped `load_from` with a script
## error, it returned nothing, and the game failed the same way at every start
## until the file was deleted (code audit of 2026-12-05, D352).
##
## Each reader takes the obvious hand-typed forms too - `"50"` for 50, `"false"`
## for false - and anything else costs only that one setting, which falls back
## to its default.


## `key` in `section` of `file`, read with `as_int`.
static func read_int(file: ConfigFile, section: String, key: String, fallback: int) -> int:
	return as_int(file.get_value(section, key, fallback), fallback)


## `key` in `section` of `file`, read with `as_bool`.
static func read_bool(file: ConfigFile, section: String, key: String, fallback: bool) -> bool:
	return as_bool(file.get_value(section, key, fallback), fallback)


## `key` in `section` of `file`, read with `as_string`.
static func read_string(file: ConfigFile, section: String, key: String, fallback: String) -> String:
	return as_string(file.get_value(section, key, fallback), fallback)


## `value` as a whole number: an int, a float (cut toward zero, as `int()`
## does), or text that is a whole number. Otherwise `fallback`.
static func as_int(value: Variant, fallback: int) -> int:
	if value is int:
		return value
	if value is float:
		return int(value)
	if value is String and (value as String).strip_edges().is_valid_int():
		return (value as String).strip_edges().to_int()
	return fallback


## `value` as true or false: a bool, a number (anything but zero is true), or
## the text "true" or "false" in any case. Otherwise `fallback`.
static func as_bool(value: Variant, fallback: bool) -> bool:
	if value is bool:
		return value
	if value is int or value is float:
		return value != 0
	if value is String:
		var word: String = (value as String).strip_edges().to_lower()
		if word == "true":
			return true
		if word == "false":
			return false
	return fallback


## `value` as text, if it is text. Otherwise `fallback`.
static func as_string(value: Variant, fallback: String) -> String:
	if value is String or value is StringName:
		return String(value)
	return fallback
