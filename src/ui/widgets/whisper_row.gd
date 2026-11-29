class_name WhisperRow
extends VBoxContainer
## One whisper as shown: its source, faint, then its words; and, in the
## whisper history once the year it was about has been played, what really
## came of it (docs/stalkleheads-design.md §8.4, §8.6, decisions.md D205, D249).
##
## **The source** (§8.7, D250) is a name and, under it, the rating the source
## claims for this whisper - never its true rating, which a player learns from
## the SOURCES list. A squeeze or crash whisper has no name and says
## "Questionable", as before.
##
## **Resting the mouse on the words says plainly what the whisper claims** -
## "Food Company A will rise" - so a player need not decode the
## wording to know which way it points (decisions.md D239). It is the claim, the
## outcome the source tells, never the truth: that stays hidden until the year
## it is about has been played.
##
## A widget: it shows what it is given and knows nothing about the screen
## holding it. Used by the Market tab, its whisper history and the Company tab.


## What a whisper's outcome reads as on screen, once known, before its figure
## (`outcome_words`, D249).
const OUTCOME_WORDS: Dictionary[NewsBands.Outlook, String] = {
	NewsBands.Outlook.FALLS_SHARPLY: "fell sharply",
	NewsBands.Outlook.FALLS: "fell",
	NewsBands.Outlook.HOLDS: "held steady",
	NewsBands.Outlook.RISES: "rose",
	NewsBands.Outlook.RISES_SHARPLY: "rose sharply",
}

## What a whisper claims, said plainly, by the outcome it tells (D239, D249).
## `%s` is the company or industry: for a company it is its value, for an
## industry its year. Placeholders until the owner words them.
const CLAIM_WORDS: Dictionary[NewsBands.Outlook, String] = {
	NewsBands.Outlook.FALLS_SHARPLY: "%s will fall sharply",
	NewsBands.Outlook.FALLS: "%s will fall",
	NewsBands.Outlook.HOLDS: "%s will hold steady",
	NewsBands.Outlook.RISES: "%s will rise",
	NewsBands.Outlook.RISES_SHARPLY: "%s will rise sharply",
}

## The plain claim of a squeeze whisper and of a crash whisper (D214).
const SQUEEZE_CLAIM: String = "%s will be squeezed"
const CRASH_CLAIM: String = "%s's squeeze will end"

## What a named source's claim reads as, under its name (D250). `%s` is the
## rating claimed. A placeholder for the owner's words.
const CLAIM_FORMAT: String = "says: %s"

## The widest claim, plus a space, sets the source column's least width, so
## every whisper's words start in the same place; a longer name widens it.
const WIDEST_SOURCE: String = "says: Questionable "


@onready var _source: Label = %Source
@onready var _text: Label = %Text
@onready var _outcome: Label = %Outcome


func _ready() -> void:
	var font: Font = _source.get_theme_font(&"font")
	var size: int = _source.get_theme_font_size(&"font_size")
	_source.custom_minimum_size.x = font.get_string_size(WIDEST_SOURCE, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	_outcome.visible = false


## `text_width` is the least width the words wrap at, in pixels. `state`
## names the company or industry in the plain claim.
func show_whisper(line: WhisperRound.Line, text_width: float, state: GameState) -> void:
	_source.text = source_words(line)
	_text.text = line.text
	_text.custom_minimum_size.x = text_width
	_text.mouse_filter = Control.MOUSE_FILTER_PASS
	_text.tooltip_text = TermTips.fit(plain_claim(line, state))


## What a whisper's source column says: the name and the claimed rating on
## two lines, or for a squeeze or crash whisper the rating alone (D250).
static func source_words(line: WhisperRound.Line) -> String:
	var claimed: String = WhisperRules.SOURCE_NAMES.get(line.claimed, "")
	if line.source_slot < 0 or line.source_name.is_empty():
		return claimed
	return "%s
%s" % [line.source_name, CLAIM_FORMAT % claimed]


## What `line` claims, in plain words: the company or industry and the outcome
## its source tells.
static func plain_claim(line: WhisperRound.Line, state: GameState) -> String:
	var name: String = _subject_name(line, state)
	match line.about:
		NewsBands.Subject.SQUEEZE:
			return SQUEEZE_CLAIM % name
		NewsBands.Subject.CRASH:
			return CRASH_CLAIM % name
	return CLAIM_WORDS.get(line.said, "%s") % name


static func _subject_name(line: WhisperRound.Line, state: GameState) -> String:
	if state == null:
		return String(line.subject)
	if line.about == NewsBands.Subject.INDUSTRY:
		var industry: IndustryState = state.market.industry_by_id(line.subject)
		if industry != null:
			return industry.definition.display_name
	else:
		var stalk: StalkState = state.stalk_by_id(line.subject)
		if stalk != null:
			return stalk.definition.display_name
	return String(line.subject)


## Shows what really came of it, under the words: its band and its figure,
## "Outcome: rose sharply (+24%)", so a player sees how far off a source was.
func show_outcome(line: WhisperRound.Line) -> void:
	_outcome.text = outcome_words(line)
	_outcome.visible = true


## What really came of an ordinary whisper, in words (D249): the band, then
## the figure to a whole percent - a company's change in value, an industry's
## year.
static func outcome_words(line: WhisperRound.Line) -> String:
	return "Outcome: %s (%s)" % [
		OUTCOME_WORDS.get(line.truth, ""), Palette.format_percent_change(line.change_percent),
	]


## What came of a squeeze or crash whisper: whether it happened (D214).
func show_squeeze_outcome(happened: bool) -> void:
	_outcome.text = "Outcome: it happened" if happened else "Outcome: it did not happen"
	_outcome.visible = true


## Says the outcome is not known yet: the year it is about is still to come.
func show_outcome_unknown() -> void:
	_outcome.text = "Outcome: not known yet"
	_outcome.visible = true


func source_text() -> String:
	return _source.text


func whisper_text() -> String:
	return _text.text


func claim_text() -> String:
	return _text.tooltip_text


## Empty while hidden.
func outcome_text() -> String:
	return _outcome.text if _outcome.visible else ""
