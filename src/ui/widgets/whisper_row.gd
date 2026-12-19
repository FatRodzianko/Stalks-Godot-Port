class_name WhisperRow
extends VBoxContainer
## One whisper as shown: its source's name and rating, faint, then its words; and, in the
## whisper history once the year it was about has been played, what really
## came of it (docs/stalkleheads-design.md §8.4, §8.6, decisions.md D205, D249).
##
## **Resting the mouse on the words says plainly what the whisper claims** -
## "Food Company A will rise" - so a player need not decode the
## wording to know which way it points (decisions.md D239). It is the claim, the
## outcome the source tells, never the truth: that stays hidden until the year
## it is about has been played.
##
## **The company a whisper names is a link** (decisions.md D299): clicking
## its name asks for that company's page. Not where the row is on that
## company's own page, and never for an industry.
##
## A widget: it shows what it is given and knows nothing about the screen
## holding it. Used by the Market tab, its whisper history and the Company tab.


## Its company's name was clicked.
signal company_requested(stalk_id: StringName)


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

## How often a rating is correct, on the source's tooltip (D443, the owner's
## words): the rating in capitals, then the percent.
const CORRECT_WORDS: String = "%s: Correct %d%% of the time"

## The widest source name, plus a space, sets the source column's width, so
## every whisper's words start in the same place.
const WIDEST_SOURCE: String = "(QUESTIONABLE) "


@onready var _source: Label = %Source
@onready var _text: RichTextLabel = %Text
@onready var _outcome: Label = %Outcome


func _ready() -> void:
	var font: Font = _source.get_theme_font(&"font")
	var size: int = _source.get_theme_font_size(&"font_size")
	_source.custom_minimum_size.x = font.get_string_size(WIDEST_SOURCE, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	_outcome.visible = false
	_text.meta_clicked.connect(_on_text_meta_clicked)


## `text_width` is the least width the words wrap at, in pixels. `state`
## names the company or industry in the plain claim. `linked` makes the
## company's name a link to its page.
func show_whisper(line: WhisperRound.Line, text_width: float, state: GameState, linked: bool = true) -> void:
	_source.text = source_words(line)
	# Who it is and how often their rating is correct, when the mouse rests on
	# the source (D306, D443).
	_source.tooltip_text = TermTips.fit(source_tooltip_words(line))
	_source.mouse_filter = Control.MOUSE_FILTER_PASS
	var company: StringName = &""
	if linked:
		company = linked_company(line, state)
	_text.text = linked_words(line.text, company, _subject_name(line, state))
	_text.custom_minimum_size.x = text_width
	_text.mouse_filter = Control.MOUSE_FILTER_PASS
	_text.tooltip_text = TermTips.fit(plain_claim(line, state))


## The company `line` names, whose name can be a link: its subject, unless
## it is about an industry. Empty for an industry or a company not found.
static func linked_company(line: WhisperRound.Line, state: GameState) -> StringName:
	if state == null or line.about == NewsBands.Subject.INDUSTRY:
		return &""
	if state.stalk_by_id(line.subject) == null:
		return &""
	return line.subject


## `text` as markup for the words: any markup in it escaped, and the first
## time `name` appears made a link to `company`. Plain when `company` is
## empty or the name does not appear.
static func linked_words(text: String, company: StringName, name: String) -> String:
	var at: int = -1
	if not company.is_empty() and not name.is_empty():
		at = text.find(name)
	if at < 0:
		return _escaped(text)
	return "%s[url=%s]%s[/url]%s" % [
		_escaped(text.substr(0, at)), company, _escaped(name), _escaped(text.substr(at + name.length())),
	]


static func _escaped(text: String) -> String:
	return text.replace("[", "[lb]")


## What a whisper's source column says (D252): the source's name, and under
## it its rating in capitals and brackets, "(CREDIBLE)". The rating alone for
## a line with no name.
static func source_words(line: WhisperRound.Line) -> String:
	var rating: String = "(%s)" % WhisperRules.SOURCE_NAMES.get(line.source, "").to_upper()
	if line.source_name.is_empty():
		return rating
	return "%s
%s" % [line.source_name, rating]


## What a whisper's source says when the mouse rests on it (D306, D443): the
## person's full name, when the content gives one, then how often the rating
## they had when it was heard is correct (`correct_words`). When that is not
## the rating they started the match with, a line between says both: "Rock
## Solid -> Credible". A squeeze or crash whisper, which has no such figure,
## says its rating alone.
static func source_tooltip_words(line: WhisperRound.Line) -> String:
	var lines: PackedStringArray = []
	if not line.source_full_name.is_empty():
		lines.append(line.source_full_name)
	var rating: String = WhisperRules.SOURCE_NAMES.get(line.source, "")
	var correct: String = correct_words(line)
	if line.person != line.source:
		lines.append("%s -> %s" % [WhisperRules.SOURCE_NAMES.get(line.person, ""), rating])
	elif correct.is_empty():
		lines.append(rating)
	if not correct.is_empty():
		lines.append(correct)
	return "\n".join(lines)


## How often whispers with `line`'s rating are correct (D443):
## "QUESTIONABLE: Correct 48% of the time". Empty for a squeeze or crash
## whisper, whose chance its rating does not set.
static func correct_words(line: WhisperRound.Line) -> String:
	if line.is_about_squeeze():
		return ""
	var rating: String = WhisperRules.SOURCE_NAMES.get(line.source, "").to_upper()
	return CORRECT_WORDS % [rating, WhisperRules.correct_percent(line.source)]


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
	return _text.get_parsed_text()


## The company its name links to, or empty when nothing is a link.
func linked_company_id() -> StringName:
	var markup: String = _text.text
	var start: int = markup.find("[url=")
	if start < 0:
		return &""
	start += "[url=".length()
	return StringName(markup.substr(start, markup.find("]", start) - start))


## Clicks the company's name, as a player would.
func click_company() -> void:
	var company: StringName = linked_company_id()
	if not company.is_empty():
		_on_text_meta_clicked(String(company))


func _on_text_meta_clicked(meta: Variant) -> void:
	company_requested.emit(StringName(String(meta)))


func claim_text() -> String:
	return _text.tooltip_text


## What the source shows when the mouse rests on it (D306).
func source_tooltip() -> String:
	return _source.tooltip_text


## Empty while hidden.
func outcome_text() -> String:
	return _outcome.text if _outcome.visible else ""
