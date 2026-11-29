class_name Dividers
extends RefCounted
## The two lines that break up the StalkleHeads tabs (decisions.md D254), so
## blocks of text do not run together:
##
## - **major** (`SectionRule`): bright green, between the sections of a tab -
##   THE DESK and SHORT INTEREST, THE MARKET and INDEX, BY YEAR, the industry
##   table and the industry below it, the parts of a company;
## - **minor** (`MinorRule`): dark green, between the items of one list - two
##   traders' chatter, two whispers, two news sections of one industry.
##
## Both are `HSeparator` theme type variations in
## `assets/themes/stalks_theme.tres`, which holds their colour and height:
## major is 13 px tall (the line in the middle, a gap above and below), minor
## 2 px. A divider placed in a `.tscn` names the variation there; one added
## from code is made here, so every tab builds them the same way.
##
## A divider never takes the mouse, so it never blocks a tooltip or a click on
## the row next to it.


const MAJOR: StringName = &"SectionRule"
const MINOR: StringName = &"MinorRule"


## A bright line between two sections.
static func major() -> HSeparator:
	return _make(MAJOR)


## A dark line between two items of one list.
static func minor() -> HSeparator:
	return _make(MINOR)


static func _make(variation: StringName) -> HSeparator:
	var rule: HSeparator = HSeparator.new()
	rule.theme_type_variation = variation
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rule
