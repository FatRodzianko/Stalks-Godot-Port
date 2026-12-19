class_name MarketTab
extends MarginContainer
## Tab 2 of a StalkleHeads match: Market Analysis (docs/stalkleheads-design.md
## §7.3). The market as a whole - the index, its P/E, the mood and how often it
## has been bull, breadth, the risk-free rate - with the index charted by year
## and the moods by year beside it.
##
## **Two halves** (decisions.md D189): the market's figures and its chart on
## the left; on the right, scrolling on its own, the year's news, the mood by
## year, and the year in review the news panel showed when the year turned.
## The tab itself does not scroll, so the left half stays put. The right
## half's three sections are divided by bright rules (`SectionRule`), brighter
## than the faint lines inside the year in review, which divide its parts
## (manual-testing.md L, decisions.md D190). A bright rule also divides THE
## MARKET's figures from INDEX, BY YEAR on the left (D254). Two whispers of one
## round have a dark rule between them, and two years of the history a bright
## one (`Dividers`, asked for by the owner on 2026-11-28).
##
## **Nothing here changes while anybody trades** (§6.2): every figure was fixed
## when the year turned, so a player can read this while the others trade and
## lose nothing. All of it is last year's published data but the bond rate,
## which is what the bond pays in the year now open (decisions.md D389).
##
## **The news (phase S8, design §8).** At the top of the right half, the
## **whispers** heard at the end of the year just played (or at the match's
## start) about the year to come, each with its source (§8.4, decisions.md
## D205); and above the year's event, the **market headline**. Both are chosen
## by `NewsSelector`; when it chose none, the slot and its heading are not
## shown at all (§8.2: an empty slot shows nothing).
##
## **VIEW HISTORY** opens every round of whispers so far, newest first, over
## the right half, each with what really came of it once its year has been
## played. It closes with CLOSE, and whenever the tab is left, so the tab
## always opens on the current whispers.


## A company's name in a whisper (D299), the year in review (D345) or what the
## year's news did (D444) was clicked.
signal company_requested(stalk_id: StringName)


const CellRowScene: PackedScene = preload("res://src/ui/widgets/cell_row.tscn")
const WhisperRowScene: PackedScene = preload("res://src/ui/widgets/whisper_row.tscn")

## The index chart's size in cells (design §7.6): the plot, plus the scale
## labels left of it and the year captions under it. A line since D188.
const CHART_WIDTH: int = 38
const CHART_HEIGHT: int = 7
const CHART_SIZE: Vector2 = Vector2(
	(CHART_WIDTH + ChartGeometry.LABEL_CHARS + 1) * ChartGeometry.CELL_WIDTH,
	(CHART_HEIGHT + 2) * ChartGeometry.LINE_HEIGHT,
)

## How many years the mood row shows.
const MOOD_YEARS: int = 10

## Characters per year on the mood row.
const MOOD_CELL: int = 3

## The width a whisper wraps at, as the event text does.
const WRAP_WIDTH: float = 240.0

## The least width a whisper's words wrap at, beside its source column.
const WHISPER_TEXT_WIDTH: float = 170.0

const BULL_MARK: String = "B"
const BEAR_MARK: String = "b"
const UNPLAYED_MARK: String = "."

enum Line { INDEX, PE, MOOD, BREADTH, RISK_FREE }

## THE MARKET table's columns, in characters, and how each lines up: the
## caption, the figure, its change on the year, a gap, and the note, which
## takes the rest. The gap is a column so no text carries spaces to make one.
const WIDTHS: Array[int] = [12, 7, 6, 1, 0]
const ALIGNS: Array[int] = [CellRow.LEFT, CellRow.RIGHT, CellRow.RIGHT, CellRow.LEFT, CellRow.LEFT]

## The note's column.
const NOTE: int = 4

## The bond line's caption: the bond by the name the Company tab's yield line
## uses (decisions.md D397). The line's note is the rest of the bond's name.
const BOND_CAPTION: String = "BERRY BONDS"


## What THIS YEAR'S NEWS says in a year with neither market news nor a squeeze,
## as the top strip says it.
const NO_EVENT: String = "No special event this year."


var _lines: Dictionary[Line, CellRow] = {}

## What the tab was last drawn for, from `shown_key`. Empty until the first
## draw. See `refresh`.
var _shown_key: String = ""

@onready var _stats: VBoxContainer = %Stats
@onready var _chart: DrawnChart = %IndexChart
@onready var _headline: Label = %Headline
@onready var _whisper_section: VBoxContainer = %WhisperSection
@onready var _whispers_title: Label = %WhispersTitle
@onready var _whispers: VBoxContainer = %Whispers
@onready var _history_button: Button = %HistoryButton
@onready var _history_frame: PanelContainer = %HistoryFrame
@onready var _history_list: VBoxContainer = %HistoryList
@onready var _close_history_button: Button = %CloseHistoryButton
@onready var _event_text: Label = %EventText
@onready var _event_effect: NewsEffectLine = %EventEffect
@onready var _squeeze_text: Label = %SqueezeText
@onready var _squeeze_effects: ColoredLines = %SqueezeEffects
@onready var _mood_chart: Label = %MoodChart
@onready var _review: YearDigestPanel = %Review


func _ready() -> void:
	_chart.custom_minimum_size = CHART_SIZE
	_whispers_title.tooltip_text = TermTips.fit(TermTips.WHISPERS)
	_history_button.tooltip_text = TermTips.fit(TermTips.WHISPER_HISTORY)
	_history_button.pressed.connect(show_history)
	_close_history_button.pressed.connect(hide_history)
	visibility_changed.connect(_on_visibility_changed)
	_review.set_narrow()
	_review.company_requested.connect(_on_review_company_requested)
	_event_effect.company_requested.connect(_on_news_company_requested)
	_squeeze_effects.company_requested.connect(_on_news_company_requested)
	var captions: Dictionary[Line, String] = {
		Line.MOOD: "Mood",
		Line.INDEX: "Index level",
		Line.PE: "Market P/E",
		Line.BREADTH: "Breadth",
		Line.RISK_FREE: BOND_CAPTION,
	}
	var tips: Dictionary[Line, String] = {
		Line.INDEX: TermTips.INDEX_LEVEL,
		Line.PE: TermTips.MARKET_PE,
		Line.MOOD: TermTips.MOOD,
		Line.BREADTH: TermTips.BREADTH,
		Line.RISK_FREE: TermTips.RISK_FREE,
	}
	for line: Line in captions:
		var row: CellRow = CellRowScene.instantiate()
		_stats.add_child(row)
		row.configure(WIDTHS, ALIGNS)
		row.show_as_line(_lines.size())
		row.set_cell(0, captions[line])
		row.set_cell_tooltip(0, tips[line])
		row.set_cell_variation(0, &"Faint")
		row.set_cell_variation(NOTE, &"Faint")
		_lines[line] = row
	# No reserved height: the right half scrolls, so the event takes the lines
	# it needs and nothing below waits under a gap (decisions.md D189).


## `player_id` is the player at this machine: the whispers shown are the
## shared ones and that player's own (design §8.5, D247).
##
## **Drawn once per year, not once per trade.** Everything on this tab is fixed
## when a year resolves: prices move only then, and the news, whispers and
## review are the year's. But `refresh` runs on every broadcast - anybody's
## trade, anybody's Ready - and freed and rebuilt every whisper row of every
## past round each time, about 400 nodes and a visible hitch by year 19 (code
## audit 2026-12-05, D350). So a refresh with nothing new to show does nothing.
func refresh(state: GameState, player_id: StringName = &"") -> void:
	var key: String = shown_key(state, player_id)
	if key == _shown_key:
		return
	_shown_key = key
	_refresh_stats(state)
	_refresh_chart(state)
	_refresh_events(state)
	_mood_chart.text = mood_chart_text(state)
	_refresh_news(state, player_id)
	_refresh_review(state)


## Everything that decides what this tab and the side panel's chatter show,
## as one string: two calls with the same key would draw the same thing.
##
## - The state itself, so a rejoin or a host migration, which bring a new copy
##   of the match, always redraws.
## - The year and the length of the history, which change together when a year
##   resolves.
## - `continued`, because playing on past the end changes the mood chart
##   without a new year (D308).
## - The player, whose own whispers are part of what is shown (D245).
static func shown_key(state: GameState, player_id: StringName) -> String:
	return "%d|%d|%d|%s|%s" % [
		state.get_instance_id(), state.year, state.history.size(),
		state.continued, player_id,
	]


## THIS YEAR'S NEWS: the market news - headline, event text, what it did - and
## then the short squeeze, if one fired or ended, as its own item (D209, D213).
## The same words as the top strip, from the same helper.
func _refresh_events(state: GameState) -> void:
	var words: YearEventText = YearEventText.of(state, state.latest_result() as EarningsYearResult)
	_show_line(_headline, words.headline)
	_show_line(_event_text, words.body)
	# The company it names is a link (D444).
	_event_effect.show_effect(words.effect_markup, words.effect_change)
	# The squeeze's sentence in the color of its lift, and what each squeeze
	# did in the color of its own direction (D398).
	_show_line(_squeeze_text, words.squeeze_text)
	if not words.squeeze_text.is_empty():
		_squeeze_text.add_theme_color_override("font_color", Palette.for_change(words.squeeze_change))
	_squeeze_effects.show_lines(words.squeeze_markups, words.squeeze_changes)
	if words.is_empty() and state.year > 0:
		_event_effect.show_plain(NO_EVENT)


static func _show_line(label: Label, text: String) -> void:
	label.text = text
	label.visible = not text.is_empty()


## The whispers `player_id` heard, or nothing where none was heard. Nothing
## says which is shared and which is theirs alone (D246).
func _refresh_news(state: GameState, player_id: StringName) -> void:
	_clear(_whispers)
	var current: WhisperRound = NewsSelector.latest_whispers(state, player_id)
	if current != null:
		for index: int in current.lines.size():
			if index > 0:
				_whispers.add_child(Dividers.minor())
			_add_whisper(_whispers, current.lines[index], state)
	_refresh_history(state, player_id)
	# The section shows while there is anything to read, now or before, and
	# the button with it: the history holds the current round too.
	var heard_any: bool = _history_list.get_child_count() > 0
	_whisper_section.visible = _whispers.get_child_count() > 0 or heard_any
	_history_button.visible = heard_any


## Every round `player_id` heard so far, newest first, with its outcomes once
## known. Rounds in which nothing was heard are left out.
func _refresh_history(state: GameState, player_id: StringName) -> void:
	_clear(_history_list)
	var rounds: Array[WhisperRound] = NewsSelector.whisper_history(state, player_id)
	rounds.reverse()
	for round: WhisperRound in rounds:
		if round.lines.is_empty():
			continue
		if _history_list.get_child_count() > 0:
			_history_list.add_child(Dividers.major())
		var heading: Label = Label.new()
		heading.theme_type_variation = &"SubHeading"
		heading.text = "ABOUT YEAR %d" % round.about_year()
		_history_list.add_child(heading)
		for moved: String in reputation_moves(state, round.year):
			var note: Label = Label.new()
			note.theme_type_variation = &"Faint"
			note.text = moved
			_history_list.add_child(note)
		for index: int in round.lines.size():
			var line: WhisperRound.Line = round.lines[index]
			if index > 0:
				_history_list.add_child(Dividers.minor())
			var row: WhisperRow = _add_whisper(_history_list, line, state)
			if not round.is_settled(state):
				row.show_outcome_unknown()
			elif line.is_about_squeeze():
				row.show_squeeze_outcome(NewsSelector.squeeze_whisper_came_true(state, round, line))
			else:
				row.show_outcome(line)


## Each source whose word changed before the round heard at the end of
## `year`, as "A. Whisper: Rock Solid -> Credible" (decisions.md D304), in
## person order. Empty for the first round. The words come from the host,
## with the year; nothing here works a reputation out.
static func reputation_moves(state: GameState, year: int) -> PackedStringArray:
	var notes: PackedStringArray = []
	if year <= NewsSelector.FIRST_WHISPER_YEAR:
		return notes
	var now: SourceReputation = NewsSelector.reputation_for_round(state, year)
	var before: SourceReputation = NewsSelector.reputation_for_round(state, year - 1)
	var names: PackedStringArray = state.market.news.source_names if state.market.news != null else PackedStringArray()
	for person: WhisperRules.Source in now.moved_from(before):
		notes.append("%s: %s -> %s" % [
			WhisperRules.source_name(person, names),
			WhisperRules.SOURCE_NAMES[before.word_of(person)],
			WhisperRules.SOURCE_NAMES[now.word_of(person)],
		])
	return notes


func _add_whisper(parent: VBoxContainer, line: WhisperRound.Line, state: GameState) -> WhisperRow:
	var row: WhisperRow = WhisperRowScene.instantiate()
	parent.add_child(row)
	row.show_whisper(line, WHISPER_TEXT_WIDTH, state)
	row.company_requested.connect(_on_whisper_row_company_requested)
	return row


func _on_whisper_row_company_requested(stalk_id: StringName) -> void:
	company_requested.emit(stalk_id)


## A company named in the year in review was clicked (D345): open it, the same
## route as a whisper's link.
func _on_review_company_requested(stalk_id: StringName) -> void:
	company_requested.emit(stalk_id)


## A company named in what the year's news did was clicked (D444): the same
## route again.
func _on_news_company_requested(stalk_id: StringName) -> void:
	company_requested.emit(stalk_id)


func _clear(container: Container) -> void:
	for child: Node in container.get_children():
		container.remove_child(child)
		child.queue_free()


## Opens the whisper history over the right half.
func show_history() -> void:
	_history_frame.visible = true


func hide_history() -> void:
	_history_frame.visible = false


func is_history_open() -> bool:
	return _history_frame.visible


func _on_visibility_changed() -> void:
	if not is_visible_in_tree():
		hide_history()


func _refresh_stats(state: GameState) -> void:
	var index: StalkState = state.stalk_by_id(EarningsMarket.INDEX_ID)
	var latest: EarningsYearResult = state.latest_result() as EarningsYearResult
	if index != null:
		var move: String = ""
		if latest != null:
			move = Palette.format_percent_change(latest.index_move_percent)
		# The index, which never splits; not the fund's price (D410).
		var levels: Array[float] = MarketReadouts.market_index_levels(state)
		var level: int = int(levels[levels.size() - 1])
		var change: int = 0
		if levels.size() > 1:
			change = level - int(levels[levels.size() - 2])
		_lines[Line.INDEX].set_texts(["Index level", str(level), Palette.format_change(change), "", move])
		_lines[Line.INDEX].set_cell_colour(2, Palette.for_change(change))

	# The P/E's change on the year, written and colored as the index's is.
	var pe_change: int = roundi(MarketReadouts.market_pe_change(state) * 10.0)
	_lines[Line.PE].set_cell(1, Palette.format_decimal(MarketReadouts.market_pe(state), 1))
	_lines[Line.PE].set_cell(2, Palette.format_change_tenths(pe_change))
	_lines[Line.PE].set_cell_colour(2, Palette.for_change(pe_change))

	var bulls: Vector2i = MarketReadouts.bull_years(state, MOOD_YEARS)
	if latest != null:
		_lines[Line.MOOD].set_cell(1, MarketMood.label(latest.mood))
		_lines[Line.MOOD].set_cell_colour(1, Palette.for_mood(latest.mood))
		_lines[Line.MOOD].set_cell(NOTE, "%d of last %d bull" % [bulls.x, bulls.y])
	else:
		_lines[Line.MOOD].set_texts(["Mood", "", "", "", ""])

	var breadth: Vector2i = MarketReadouts.breadth(state)
	if breadth.y > 0:
		_lines[Line.BREADTH].set_cell(1, "%d/%d" % [breadth.x, breadth.y])
		_lines[Line.BREADTH].set_cell(NOTE, "Rose this year")
	else:
		_lines[Line.BREADTH].set_texts(["Breadth", "", "", "", ""])

	var bond: StalkState = state.stalk_by_id(EarningsMarket.BOND_ID)
	_lines[Line.RISK_FREE].set_cell(1, Palette.format_percent_decimal(MarketReadouts.risk_free_percent(state)))
	# The rate's change on the year, in tenths, as the index's change is shown.
	var rate_change: int = MarketReadouts.bond_rate_change_tenths(state)
	_lines[Line.RISK_FREE].set_cell(2, Palette.format_change_tenths(rate_change))
	_lines[Line.RISK_FREE].set_cell_colour(2, Palette.for_change(rate_change))
	if bond != null:
		# The caption has the start of the name; the note is what is left of it.
		_lines[Line.RISK_FREE].set_cell(NOTE, bond.definition.display_name.trim_prefix(BOND_CAPTION).strip_edges())


## The index level each year as a line: a level is read for its path, not
## compared bar against bar (decisions.md D188).
func _refresh_chart(state: GameState) -> void:
	# The index, which never splits; not the fund's price (D410).
	var levels: Array[float] = MarketReadouts.market_index_levels(state)
	var values: PackedFloat32Array = []
	var captions: PackedStringArray = []
	var tips: PackedStringArray = []
	for year: int in levels.size():
		values.append(levels[year])
		captions.append(str(year))
		tips.append("Year %d\nIndex %d" % [year, roundi(levels[year])])
	var series: Array[PackedFloat32Array] = [values]
	_chart.show_lines(series, PackedStringArray(["Index"]), captions, tips)


## Two lines: the latest ten year numbers, and under each the mood it was -
## `B` bull, `b` bear, `.` not played yet. A string, so a test asserts it.
static func mood_chart_text(state: GameState) -> String:
	var first: int = maxi(1, state.year - MOOD_YEARS + 1)
	var numbers: String = ""
	var marks: String = ""
	for year: int in range(first, first + MOOD_YEARS):
		if year > state.settings.max_years and not state.continued:
			break
		numbers += str(year).rpad(MOOD_CELL)
		var mark: String = UNPLAYED_MARK
		var result: YearResult = MarketReadouts.result_for_year(state, year)
		if result != null:
			mark = BULL_MARK if result.mood == MarketMood.Value.BULL else BEAR_MARK
		marks += mark.rpad(MOOD_CELL)
	return "%s\n%s" % [numbers.rstrip(" "), marks.rstrip(" ")]


## The year in review, as the news panel shows it when the year turns, kept
## here under the mood so it can be read again (decisions.md D189). Hidden in
## year 0, which has no year to review.
func _refresh_review(state: GameState) -> void:
	var digest: YearDigest = YearDigest.for_latest_year(state)
	_review.visible = digest != null
	if digest != null:
		_review.show_digest(digest, state)


func headline_text() -> String:
	return _headline.text if _headline.visible else ""


## THIS YEAR'S NEWS as shown, one entry per visible line, top to bottom.
func event_texts() -> PackedStringArray:
	var out: PackedStringArray = []
	for label: Label in [_headline, _event_text]:
		if label.visible and not label.text.is_empty():
			out.append(label.text)
	if _event_effect.visible:
		out.append(_event_effect.words())
	if _squeeze_text.visible and not _squeeze_text.text.is_empty():
		out.append(_squeeze_text.text)
	if _squeeze_effects.visible:
		out.append_array(_squeeze_effects.lines_text())
	return out


## The current whispers as shown, `source | words` per line; empty when the
## section is hidden.
func whisper_texts() -> PackedStringArray:
	return _row_texts(_whispers if _whisper_section.visible else null)


## The current whispers' rows, then the history's, for tests.
func whisper_rows() -> Array[WhisperRow]:
	var rows: Array[WhisperRow] = []
	for list: VBoxContainer in [_whispers, _history_list]:
		for child: Node in list.get_children():
			if child is WhisperRow:
				rows.append(child as WhisperRow)
	return rows


## The plain claim each current whisper shows when the mouse rests on it
## (D239), in the order shown.
func whisper_claims() -> PackedStringArray:
	var claims: PackedStringArray = []
	for child: Node in _whispers.get_children():
		if child is WhisperRow:
			claims.append((child as WhisperRow).claim_text())
	return claims


## What each current whisper's source shows when the mouse rests on it
## (D306), in the order shown.
func whisper_source_tooltips() -> PackedStringArray:
	var tips: PackedStringArray = []
	for child: Node in _whispers.get_children():
		if child is WhisperRow:
			tips.append((child as WhisperRow).source_tooltip())
	return tips


## The whisper history as listed: each round's heading, then each whisper as
## `source | words | outcome`.
func history_texts() -> PackedStringArray:
	return _row_texts(_history_list)


func _row_texts(container: VBoxContainer) -> PackedStringArray:
	var texts: PackedStringArray = []
	if container == null:
		return texts
	for child: Node in container.get_children():
		if child is WhisperRow:
			var row: WhisperRow = child
			var parts: PackedStringArray = [row.source_text(), row.whisper_text()]
			if not row.outcome_text().is_empty():
				parts.append(row.outcome_text())
			texts.append(" | ".join(parts))
		elif child is Label:
			texts.append((child as Label).text)
	return texts


func review() -> YearDigestPanel:
	return _review


func index_chart() -> DrawnChart:
	return _chart


func stat_line(line: Line) -> String:
	return _lines[line].line_text()


## The table's line for `line`, for tests of how it is drawn.
func stat_row(line: Line) -> CellRow:
	return _lines[line]
