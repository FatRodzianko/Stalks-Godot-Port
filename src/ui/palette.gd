class_name Palette
extends RefCounted
## The single source of truth for colour in this game.
##
## The shared Theme in `assets/themes/` is generated from these values, so the
## two can never drift. Scripts use these constants directly for genuinely
## *dynamic* colour — a price change is green or red depending on its sign, which
## no stylebox can express. That is not the same thing as a per-node colour
## override in a scene file, which remains banned (see CLAUDE.md, UI).
##
## The look: a dark trading terminal. Green means the market moved your way, warm
## red means it did not.


# Surfaces, darkest to lightest.
const BACKGROUND: Color = Color("0d1411")
const SURFACE: Color = Color("141e19")
const SURFACE_RAISED: Color = Color("1e2b24")
const BORDER: Color = Color("2a3a32")
const BORDER_STRONG: Color = Color("3c5048")

# Text.
const TEXT: Color = Color("e7eee9")
const TEXT_MUTED: Color = Color("9aaca1")
const TEXT_FAINT: Color = Color("6e8176")

# Market direction. Used for prices, changes, dividends and mood.
const BULL: Color = Color("6ee7a0")
const BEAR: Color = Color("e5947a")

# A small move, a few percent either way: the holdings panel's small move marks
# (decisions.md D371). BULL and BEAR, lightened.
const BULL_SLIGHT: Color = Color("b1ebc8")
const BEAR_SLIGHT: Color = Color("e6c6b7")

# Interaction and alarm.
const ACCENT: Color = Color("6ee7a0")
const ACCENT_DIM: Color = Color("2f6b4c")
const DANGER: Color = Color("e5604f")
const BANKRUPT: Color = Color("7a2f28")

# Something waiting to be read: the unread-message dot (decisions.md D192).
# Its "nothing unread" partner is TEXT_FAINT, the rankings' away dot.
const UNREAD: Color = Color("e7cf6e")

# A quantity box's most-affordable number when it counts borrowing on margin: a
# greyed BEAR, so it reads as the faint hint, in the colour of owing (D268).
# The theme's MarginLineEdit uses it as the placeholder colour.
const MARGIN_HINT: Color = Color("955f4f")

# The theme's `Caution` label: between Bull's green and Danger's red, for a
# figure that is neither safe nor in danger (the margin account's equity and
# fall lines, D274). The same yellow as UNREAD.
const CAUTION: Color = Color("e7cf6e")

# The MUSIC tab's level meter climbs green, CAUTION, this orange, then DANGER
# as a bar nears the top (D295). Only the meter uses it.
const METER_HOT: Color = Color("e7a05e")


## Colour for a price movement: green up, red down, muted when nothing happened.
static func for_change(delta: int) -> Color:
	if delta > 0:
		return BULL
	if delta < 0:
		return BEAR
	return TEXT_FAINT


## Colour for a year's market mood.
static func for_mood(mood: MarketMood.Value) -> Color:
	return BEAR if mood == MarketMood.Value.BEAR else BULL


## A signed figure written the way a market board writes it: +15, -8, or an
## em dash when it did not move.
## "Ann", "Ann and Bob", "Ann, Bob and Cal". Names read better than a count
## when the reader is deciding whether to wait for somebody in particular.
## `text` with its first letter capitalised and the rest left alone: a caption
## or a phrase on the StalkleHeads screens reads as a sentence does
## (decisions.md D185). Not Godot's `capitalize()`, which capitalises every
## word.
static func sentence_case(text: String) -> String:
	if text.is_empty():
		return text
	return text.left(1).to_upper() + text.substr(1)


## "first", "second" ... "tenth", in words, for sentences such as "your third
## miss". Past ten, the figure: "11th".
static func ordinal_word(value: int) -> String:
	var words: PackedStringArray = [
		"first", "second", "third", "fourth", "fifth",
		"sixth", "seventh", "eighth", "ninth", "tenth",
	]
	if value >= 1 and value <= words.size():
		return words[value - 1]
	return MarketReadouts.ordinal(value)


static func list_names(names: PackedStringArray) -> String:
	if names.is_empty():
		return ""
	if names.size() == 1:
		return names[0]
	var all_but_last: PackedStringArray = names.slice(0, names.size() - 1)
	return "%s and %s" % [", ".join(all_but_last), names[names.size() - 1]]


static func format_change(delta: int) -> String:
	if delta > 0:
		return "+%d" % delta
	if delta < 0:
		return str(delta)
	return "—"


## A signed change kept in tenths, written to one place the way
## `format_change` writes a whole one: +0.5, -2.2, or an em dash when it did
## not move. For the Market tab's P/E and bond rate changes (decisions.md
## D393).
static func format_change_tenths(tenths: int) -> String:
	if tenths == 0:
		return format_change(0)
	var text: String = format_decimal(float(absi(tenths)) / 10.0, 1)
	if tenths > 0:
		return "+" + text
	return "-" + text


## What a figure that does not exist is printed as: a P/E with no earnings, an
## average of nothing (`MarketReadouts.NONE`).
const NO_FIGURE: String = "--"


## A ratio to a fixed number of decimal places: 12.6, 9.40. `--` for NAN.
static func format_decimal(value: float, places: int) -> String:
	if is_nan(value):
		return NO_FIGURE
	return ("%." + str(places) + "f") % value


## A dividend per share, kept in tenths of a dollar
## (`DividendRules.dividend_tenths`), as dollars to one place: 7 is 0.7, 30 is
## 3.0. One place is all of it, so what is written is exactly what a share is
## owed. A row that pays nothing is a plain 0, so that it reads as "none" and
## not as a small figure (decisions.md D385).
static func format_dividend(tenths: int) -> String:
	if tenths == 0:
		return "0"
	return format_decimal(float(tenths) / float(DividendRules.TENTHS), 1)


## A ratio to a fixed number of places, signed: +0.84, -0.24. `--` for NAN.
static func format_signed_decimal(value: float, places: int) -> String:
	if is_nan(value):
		return NO_FIGURE
	var text: String = format_decimal(value, places)
	if value > 0.0 and text.to_float() > 0.0:
		return "+" + text
	return text


## A percentage rounded to a whole number, signed: +6%, -4%, 0%. `--` for NAN.
static func format_percent_change(value: float) -> String:
	if is_nan(value):
		return NO_FIGURE
	var whole: int = roundi(value)
	if whole > 0:
		return "+%d%%" % whole
	return "%d%%" % whole


## `format_percent_change` in at most `room` characters: "+4800%" while that
## fits, else "+48.0K%", as `short_number` shortens. Splits multiply a holding,
## so what it has gained has no top.
static func short_percent_change(value: float, room: int) -> String:
	if is_nan(value):
		return NO_FIGURE
	# Past what an int holds, `roundi` gives a nonsense negative.
	var capped: float = clampf(value, -float(MoneyRules.CEILING), float(MoneyRules.CEILING))
	var exact: String = format_percent_change(capped)
	if exact.length() <= room:
		return exact
	var sign: String = "-" if capped < 0.0 else "+"
	return "%s%s%%" % [sign, short_number(absi(roundi(capped)), 0)]


## A percentage rounded to a whole number, unsigned: 38%. `--` for NAN.
static func format_percent(value: float) -> String:
	if is_nan(value):
		return NO_FIGURE
	return "%d%%" % roundi(value)


## A percentage to one decimal place: 3.0%. `--` for NAN.
static func format_percent_decimal(value: float) -> String:
	if is_nan(value):
		return NO_FIGURE
	return "%.1f%%" % value


## Colour for a percentage move, by the sign of its rounded value, so a move
## printed as 0% is never coloured as though it went somewhere.
static func for_percent(value: float) -> Color:
	if is_nan(value):
		return TEXT_FAINT
	return for_change(roundi(value))


## Currency, with thousands separators. Money is always an integer here, so there
## is never a decimal part to show.
static func format_money(amount: int) -> String:
	var negative: bool = amount < 0
	var digits: String = str(absi(amount))
	var grouped: String = ""
	var count: int = 0
	for i: int in range(digits.length() - 1, -1, -1):
		grouped = digits[i] + grouped
		count += 1
		if count % 3 == 0 and i > 0:
			grouped = "," + grouped
	return ("-$" if negative else "$") + grouped


## A whole number in at most `room` characters: exact while it fits, else three
## figures and K, M, B, T or Q - 999999 in five is "999K", 1234567 is "1.23M",
## a trillion "1.00T", a quadrillion "1.00Q" (decisions.md D371, D378). **Cut down, never rounded up**, so a shortened count is
## never more than the player has. The exact figure belongs in a tooltip.
static func short_number(value: int, room: int) -> String:
	var exact: String = str(value)
	if exact.length() <= room:
		return exact
	var sign: String = "-" if value < 0 else ""
	var size: int = absi(value)
	var unit: int = 1000
	var letter: String = "K"
	if size >= 1000000000000000:
		unit = 1000000000000000
		letter = "Q"
	elif size >= 1000000000000:
		unit = 1000000000000
		letter = "T"
	elif size >= 1000000000:
		unit = 1000000000
		letter = "B"
	elif size >= 1000000:
		unit = 1000000
		letter = "M"
	var whole: int = size / unit
	if whole >= 100:
		return "%s%d%s" % [sign, whole, letter]
	# Divided by a tenth or a hundredth of the unit, not multiplied first: a
	# count in the quadrillions times a hundred is past what an int holds.
	if whole >= 10:
		return "%s%d.%d%s" % [sign, whole, (size / (unit / 10)) % 10, letter]
	return "%s%d.%02d%s" % [sign, whole, (size / (unit / 100)) % 100, letter]


## Currency in at most `room` characters: `format_money` while it fits, else
## the short form with its dollar sign, "$2.02B".
static func short_money(amount: int, room: int) -> String:
	var exact: String = format_money(amount)
	if exact.length() <= room:
		return exact
	var sign: String = "-$" if amount < 0 else "$"
	return sign + short_number(absi(amount), 0)


## Money made or lost: `format_money` with a plus sign on a gain.
static func format_money_change(amount: int) -> String:
	if amount > 0:
		return "+" + format_money(amount)
	return format_money(amount)


## `short_money` with a plus sign on a gain, "+$2.02B", the sign counted in
## `room`.
static func short_money_change(amount: int, room: int) -> String:
	if amount > 0:
		return "+" + short_money(amount, room - 1)
	return short_money(amount, room)
