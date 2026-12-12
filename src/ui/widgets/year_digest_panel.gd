class_name YearDigestPanel
extends VBoxContainer
## The year in review: a StalkleHeads year's fundamentals in one panel, shown
## inside the year's news when the year turns (docs/stalkleheads-design.md
## §6.3).
##
## Shows a `YearDigest`, which `sim` builds; this only lays it out. The mood
## line reads in the order it was decided - the market's move first, the label
## after - because in this mode the label is a consequence, not a cause (§6.3).
##
## **A fixed shape.** The four outlier lines are always there; a year with no
## dividend cut has that line blank rather than missing (no filler text either:
## design §8.2 rule 3), so the panel is the same height every year
## (decisions.md D125).
##
## **Two layouts.** Wide, in the news panel when the year turns. **Narrow**
## (`set_narrow`), half the Market tab, where it is shown as well so the year
## can be read again without reopening the news (decisions.md D189): the market
## line becomes two, the industries two columns, and each outlier two lines,
## its caption above the company and the figure.
##
## The design's sketch also has an event headline and a whisper. The year's
## event is already in the news panel around this one; the headline and the
## whispers (phase S8) are on the Market tab, beside the narrow copy of this
## panel, rather than repeated here (decisions.md D203).
##
## **MARGIN CALLS** comes next, under a bright rule, for **every** player and
## only in a year with something to announce: anybody's margin call, forced
## sale or wipe-out, one line each (`MarginAnnouncementText`, decisions.md
## D339). In the narrow layout each line becomes two, the detail under the name
## and the event.
##
## **YOUR MARGIN ACCOUNT** (margin-trading-study.md §12 E) is a section at the
## foot, under another bright rule, only for the player it is shown to and only
## in a year their account had anything happen: a forced sale, interest, a call
## or a wipe-out. It holds the figures the public lines leave out (what is
## owed, the interest), so it needs the viewer's id; without one, and in a year
## with nothing to say, it is not there.


## A company named in an outlier line was clicked: open its page (D345). The
## screen holding the panel decides how; the panel only says which company.
signal company_requested(stalk_id: StringName)


const CellRowScene: PackedScene = preload("res://src/ui/widgets/cell_row.tscn")

## A `CellRow` as its scene makes it, with no padding: the narrow layout's.
const PLAIN_ROW: StringName = &"BareRow"

## A list of striped lines: no space between them, so each line's rule lies
## directly on the next line (the Theme's `GridVBox`, as the side panel's).
const LINE_LIST: StringName = &"GridVBox"

## A grid with no space between its columns (the Theme's `FlushGrid`), so the
## wide layout's industries sit on the character grid.
const FLUSH_GRID: StringName = &"FlushGrid"

## Captions for the outlier lines. Each says what the line measures
## (decisions.md D372): the first is the year's largest growth in profit and
## the second its largest fall in margin, and neither is measured against
## anybody's expectations, which is what "earnings surprise" and
## "disappointment" mean on a real market.
const SURPRISE: String = "Biggest profit growth"
const DISAPPOINTMENT: String = "Biggest margin decline"
const DIVIDEND_CUT: String = "Biggest dividend cut"
const DESK_PICK: String = "The desk piled into"

## The wide layout's title over the outlier lines. The owner's words (D372).
const FOCUS_TITLE: String = "STALKS IN FOCUS"

## **One grid for the market line and the industries of the wide layout
## (decisions.md D344, narrowed by D372).** Their columns start at the same
## three places: 0, `COLUMN_CHARS` and twice that. Each industry's name and
## move; the market's move, its P/E and its momentum.
##
## 28 rather than 27, the old caption width: the market's first column needs
## "The Market:", the move and the mood with a space either side of the move
## and after the mood, which is 28 with a four-character move.
const COLUMN_CHARS: int = 28

## **The rest of the wide layout is plain lines, off the grid (D372).** An
## outlier or a line of YOUR MARGIN ACCOUNT is a sentence, not a row of a
## table: nobody compares "Profit +46%" with "2 -> 0" down a column. On the
## grid each was cut into three and spread over 28-character columns, which
## left long gaps and cut off a long figure with a third of the line empty.
## Now each cell is as wide as its own text plus `TEXT_GAP_CHARS`, and the
## last takes the rest of the line. MARGIN ANNOUNCEMENTS keeps columns, since
## its names and events are compared down the list, but its name column is
## only as wide as the longest name shown.
##
## The outliers (under their own title, STALKS IN FOCUS, and a bright rule)
## and YOUR MARGIN ACCOUNT are ruled and striped (`CellRow.show_as_line`);
## the market line, the industries and MARGIN ANNOUNCEMENTS are plain. The
## industries are three to a line, one `CellRow` per line.
## The narrow layout, in half the Market tab, is not changed.
const TEXT_GAP_CHARS: int = 2

## The gap after a caption, which ends in a colon: one space, as in a sentence.
const CAPTION_GAP_CHARS: int = 1

## The wide layout's whole width: three columns. The news panel is this wide.
const WIDE_CHARS: int = 3 * COLUMN_CHARS

## The narrow layout's caption and company widths, unchanged by the grid.
const CAPTION_CHARS: int = 27
const COMPANY_CHARS: int = 26
const INDUSTRY_NAME_CHARS: int = 20
const INDUSTRY_MOVE_CHARS: int = 6

## Space after each industry's move, so the next name does not touch it. The
## three make one column of the grid.
const INDUSTRY_GAP_CHARS: int = COLUMN_CHARS - INDUSTRY_NAME_CHARS - INDUSTRY_MOVE_CHARS

## The wide market line's first column: "The Market:", the move and the mood.
## The move is written with a space before it, and the mood, "-> bear..." at its
## longest (10), keeps a space before the next column.
const MARKET_CAPTION_CHARS: int = 11
const MARKET_MOVE_CHARS: int = 6
const MARKET_MOOD_CHARS: int = COLUMN_CHARS - MARKET_CAPTION_CHARS - MARKET_MOVE_CHARS

## The narrow layout's widths: an industry name and gap that put two columns in
## half the Market tab, and the indent under an outlier's caption.
const HALF_INDUSTRY_NAME_CHARS: int = 18
const HALF_INDUSTRY_GAP_CHARS: int = 1
const HALF_INDENT_CHARS: int = 2

## The narrow layout's line, in characters (half the Market tab), and the
## least of a company's name it shows however long the figure after it.
const HALF_LINE_CHARS: int = 50
const HALF_NAME_AT_LEAST_CHARS: int = 8

## The narrow layout's width for a public line's player name.
const HALF_NAME_CHARS: int = 18

## The wide layout's width for a public line's event.
const EVENT_CHARS: int = 14


@onready var _title: CellRow = %TitleRow
@onready var _market: CellRow = %MarketRow
@onready var _industries: GridContainer = %Industries
@onready var _outliers: VBoxContainer = %Outliers
@onready var _focus_rule: HSeparator = %DividerB

## The dark rule under the outliers. Only the narrow layout shows it: in the
## wide one the last striped line has a rule of its own, and a second one
## 4 px under it parted nothing (D372).
@onready var _outliers_end: HSeparator = %DividerC

## The wide layout's title over the outliers; gone in the narrow layout.
var _focus_title: CellRow

var _industry_rows: Dictionary[StringName, CellRow] = {}
var _outlier_rows: Array[CellRow] = []

## The narrow layout's extra lines: the market's second line, and each
## outlier's line under its caption. Empty in the wide layout.
var _narrow: bool = false
## What carries into the year after the one reviewed (decisions.md D396). In
## the wide layout "Year 7:", the momentum and the bond's rate, on the market
## line's columns. In the narrow layout the momentum alone: the Market tab's
## own table, beside it, has the rest.
var _next: CellRow
var _outlier_details: Array[CellRow] = []

## The company each outlier line names this year, in line order; empty for a
## line with nothing to show. What a click on a name opens (D345).
var _outlier_ids: Array[StringName] = [&"", &"", &"", &""]

## The wide layout's industry lines, three industries to a line, and where
## each industry's first cell is: its line and the cell in it.
var _industry_lines: Array[CellRow] = []
var _industry_table: VBoxContainer

## The wide layout's lists of margin lines, everybody's and the viewer's.
var _public_lines: VBoxContainer
var _margin_lines: VBoxContainer
var _industry_places: Dictionary[StringName, Vector2i] = {}

## The public margin section: one box holding its rule, title and lines, built
## on first use and grown as a year needs more lines.
var _public_box: VBoxContainer
var _public_rows: Array[CellRow] = []

## The margin section: its rule, title and lines, built on first use.
var _margin_rule: HSeparator
var _margin_title: CellRow
var _margin_rows: Array[CellRow] = []


func _ready() -> void:
	_title.configure([0, 8], [CellRow.LEFT, CellRow.RIGHT])
	_title.set_cell_variation(0, &"SubHeading")
	_title.show_as_row()
	_market.show_as_row()
	_outliers.theme_type_variation = LINE_LIST
	_focus_rule.theme_type_variation = Dividers.MAJOR
	_outliers_end.visible = false
	_focus_title = CellRowScene.instantiate()
	add_child(_focus_title)
	move_child(_focus_title, _outliers.get_index())
	_focus_title.configure([0])
	_focus_title.set_cell_variation(0, &"SubHeading")
	_focus_title.set_texts([FOCUS_TITLE])
	_focus_title.show_as_row()
	_market.configure([MARKET_CAPTION_CHARS, MARKET_MOVE_CHARS, MARKET_MOOD_CHARS, 0])
	_next = CellRowScene.instantiate()
	add_child(_next)
	move_child(_next, _market.get_index() + 1)
	_next.configure([MARKET_CAPTION_CHARS, MARKET_MOVE_CHARS + MARKET_MOOD_CHARS, 0])
	_next.set_cell_tooltip(1, TermTips.SENTIMENT)
	_next.set_cell_tooltip(2, TermTips.RISK_FREE)
	_next.show_as_row()
	# No space between the industries' columns, so they sit on the grid.
	_industries.theme_type_variation = FLUSH_GRID
	_market.set_cell_tooltip(3, TermTips.MARKET_PE)
	for caption: String in [SURPRISE, DISAPPOINTMENT, DIVIDEND_CUT, DESK_PICK]:
		var row: CellRow = CellRowScene.instantiate()
		_outliers.add_child(row)
		row.cell_pressed.connect(_on_outlier_row_cell_pressed.bind(_outlier_rows.size()))
		_outlier_rows.append(row)


## Switches to the narrow layout, for half the Market tab. Call once, before
## the first `show_digest`.
func set_narrow() -> void:
	if _narrow:
		return
	_narrow = true
	# Ordinary spacing rather than tight: half the tab is narrow, so the panel
	# is long, and tight lines run together (manual-testing.md L).
	theme_type_variation = &""
	_outliers.theme_type_variation = &""
	_focus_rule.theme_type_variation = &""
	_outliers_end.visible = true
	_focus_title.queue_free()
	_focus_title = null
	_title.set_framed(PLAIN_ROW)
	# The Market tab's own table, beside this, has the move, the mood, the
	# P/E and the bond rate. Only the momentum is not there (D396).
	_market.visible = false
	_next.set_framed(PLAIN_ROW)
	_next.configure([0])
	_next.set_cell_tooltip(0, TermTips.SENTIMENT)
	_industries.columns = 2
	# The narrow layout has no grid to keep; the theme's gap parts its columns.
	_industries.theme_type_variation = &""
	for index: int in _outlier_rows.size():
		var caption: CellRow = _outlier_rows[index]
		caption.configure([0])
		caption.set_framed(PLAIN_ROW)
		caption.set_cell_variation(0, &"Faint")
		var detail: CellRow = CellRowScene.instantiate()
		_outliers.add_child(detail)
		_outliers.move_child(detail, caption.get_index() + 1)
		detail.configure([HALF_INDENT_CHARS, COMPANY_CHARS, 0])
		detail.cell_pressed.connect(_on_outlier_row_cell_pressed.bind(index))
		_outlier_details.append(detail)


## Lays out `digest`. `state` is what names the companies and industries.
func show_digest(digest: YearDigest, state: GameState, viewer_id: StringName = &"") -> void:
	_title.set_texts(["THE YEAR IN REVIEW", "Year %d" % digest.year])

	var move: String = Palette.format_percent_change(digest.index_move_percent)
	var mood: String = "-> %s" % MarketMood.label(digest.mood)
	var pe: String = "Market P/E %s" % Palette.format_decimal(digest.market_pe, 1)
	var sentiment: String = "Year %d momentum %s" % [digest.year + 1, Palette.format_percent_change(digest.next_sentiment)]
	_market.set_cell_colour(1, Palette.for_percent(digest.index_move_percent))
	_market.set_cell_colour(2, Palette.for_mood(digest.mood))
	if _narrow:
		_next.set_texts([sentiment])
		_next.set_cell_colour(0, Palette.for_percent(digest.next_sentiment))
	else:
		_market.set_texts(["The Market:", " " + move, mood, pe])
		# The digest is always the latest year's, so the rate now open and its
		# change on the year are the state's own.
		var rate: float = MarketReadouts.risk_free_percent(state)
		var rate_before: float = rate - float(MarketReadouts.bond_rate_change_tenths(state)) / 10.0
		_next.set_texts([
			"Year %d:" % (digest.year + 1),
			" Momentum %s" % Palette.format_percent_change(digest.next_sentiment),
			"BERRY BONDS %s -> %s" % [
				Palette.format_percent_decimal(rate_before), Palette.format_percent_decimal(rate),
			],
		])
		_next.set_cell_colour(1, Palette.for_percent(digest.next_sentiment))

	_show_industries(digest)

	_show_outlier(0, digest.surprise_id, state,
		"Profit %s" % Palette.format_percent_change(digest.surprise_profit_percent))
	_show_outlier(1, digest.disappointment_id, state, "Margin %s -> %s" % [
		Palette.format_percent(digest.disappointment_margin_before),
		Palette.format_percent(digest.disappointment_margin_after),
	])
	var cut: String = "%s -> %s" % [
		Palette.format_dividend(digest.dividend_before), Palette.format_dividend(digest.dividend_after),
	]
	if digest.dividend_cut_in_distress:
		cut += ", now in distress"
	_show_outlier(2, digest.dividend_cut_id, state, cut)
	_show_outlier(3, digest.desk_pick_id, state, _desk_detail(digest))
	var margin: MarginYearChange = null
	if not viewer_id.is_empty():
		margin = digest.margin_for(viewer_id)
	_show_public_margin(digest, state)
	_show_margin(margin, state)
	# A margin section opens with a bright rule of its own; the dark one over
	# it would make two lines.
	var margin_follows: bool = (_public_box != null and _public_box.visible) or (_margin_rule != null and _margin_rule.visible)
	_outliers_end.visible = _narrow and not margin_follows


## Everybody's margin events, or nothing (D339).
func _show_public_margin(digest: YearDigest, state: GameState) -> void:
	var lines: Array[PackedStringArray] = MarginAnnouncementText.lines(digest.margin_changes, state)
	if _public_box == null:
		if lines.is_empty():
			return
		_public_box = VBoxContainer.new()
		_public_box.theme_type_variation = theme_type_variation
		add_child(_public_box)
		# Above the viewer's own account, if that was built first.
		if _margin_rule != null:
			move_child(_public_box, _margin_rule.get_index())
		_public_box.add_child(Dividers.major())
		var title: CellRow = CellRowScene.instantiate()
		_public_box.add_child(title)
		title.configure([0])
		title.set_cell_variation(0, &"SubHeading")
		title.set_texts([MarginAnnouncementText.HEADING])
		if not _narrow:
			title.show_as_row()
			_public_lines = _line_list()
			_public_box.add_child(_public_lines)
	_public_box.visible = not lines.is_empty()

	var per_line: int = 2 if _narrow else 1
	while _public_rows.size() < lines.size() * per_line:
		var row: CellRow = CellRowScene.instantiate()
		if _narrow:
			_public_box.add_child(row)
		else:
			_public_lines.add_child(row)
		# The wide layout sizes its cells when it shows a line.
		if _narrow and _public_rows.size() % 2 == 0:
			row.configure([HALF_NAME_CHARS, 0])
			row.set_cell_variation(1, &"Danger")
		elif _narrow:
			row.configure([HALF_INDENT_CHARS, 0])
		_public_rows.append(row)
	for row: CellRow in _public_rows:
		row.visible = false
	for index: int in lines.size():
		var line: PackedStringArray = lines[index]
		if _narrow:
			_public_rows[index * 2].set_texts([line[0], line[1]])
			_public_rows[index * 2].visible = true
			_public_rows[index * 2 + 1].set_texts(["", line[2]])
			# A forced sale of several companies can run past the line; it
			# is cut, and whole in its tooltip, as in the wide layout (D375).
			_public_rows[index * 2 + 1].set_cell_tooltip_when_clipped(1, line[2])
			_public_rows[index * 2 + 1].visible = true
		else:
			# The name column is as wide as the longest name shown.
			var longest: String = ""
			for other: PackedStringArray in lines:
				if other[0].length() > longest.length():
					longest = other[0]
			_public_rows[index].configure([_fitted(longest), EVENT_CHARS, 0])
			_public_rows[index].set_cell_variation(1, &"Danger")
			_public_rows[index].set_texts(line)
			# A forced sale of several companies can run past the line.
			_public_rows[index].set_cell_tooltip_when_clipped(2, line[2])
			# Plain, as before D372: a rule under a single announcement read
			# as a second section divider (the owner, D372).
			_public_rows[index].show_as_row()
			_public_rows[index].visible = true


func _show_industries(digest: YearDigest) -> void:
	for index: int in digest.industries.size():
		var entry: Array = digest.industries[index]
		var industry_id: StringName = entry[0]
		var move: float = entry[2]
		var row: CellRow
		var first_cell: int = 0
		if _narrow:
			row = _narrow_industry_row(industry_id)
		else:
			if not _industry_places.has(industry_id):
				@warning_ignore("integer_division")
				_industry_places[industry_id] = Vector2i(index / 3, (index % 3) * 3)
			var place: Vector2i = _industry_places[industry_id]
			row = _industry_line(place.x)
			first_cell = place.y
		row.set_cell(first_cell, entry[1])
		row.set_cell(first_cell + 1, Palette.format_percent_change(move))
		row.set_cell_colour(first_cell + 1, Palette.for_percent(move))


func _line_list() -> VBoxContainer:
	var list: VBoxContainer = VBoxContainer.new()
	list.theme_type_variation = LINE_LIST
	list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return list


## The narrow layout's row for one industry: a cell of the grid.
func _narrow_industry_row(industry_id: StringName) -> CellRow:
	var row: CellRow = _industry_rows.get(industry_id)
	if row == null:
		row = CellRowScene.instantiate()
		_industries.add_child(row)
		row.configure(
			[HALF_INDUSTRY_NAME_CHARS, INDUSTRY_MOVE_CHARS, HALF_INDUSTRY_GAP_CHARS],
			[CellRow.LEFT, CellRow.RIGHT],
		)
		_industry_rows[industry_id] = row
	return row


## The wide layout's `number`th industry line: three industries, each a name,
## a move and a gap, which together are one column of the grid. The last gap
## takes what is left, so the line is never wider than the panel.
func _industry_line(number: int) -> CellRow:
	if _industry_table == null:
		_industry_table = _line_list()
		_industry_table.theme_type_variation = &"TightVBox"
		add_child(_industry_table)
		move_child(_industry_table, _industries.get_index() + 1)
		_industries.visible = false
	while _industry_lines.size() <= number:
		var line: CellRow = CellRowScene.instantiate()
		_industry_table.add_child(line)
		line.configure(
			[
				INDUSTRY_NAME_CHARS, INDUSTRY_MOVE_CHARS, INDUSTRY_GAP_CHARS,
				INDUSTRY_NAME_CHARS, INDUSTRY_MOVE_CHARS, INDUSTRY_GAP_CHARS,
				INDUSTRY_NAME_CHARS, INDUSTRY_MOVE_CHARS, 0,
			],
			[
				CellRow.LEFT, CellRow.RIGHT, CellRow.LEFT,
				CellRow.LEFT, CellRow.RIGHT, CellRow.LEFT,
				CellRow.LEFT, CellRow.RIGHT, CellRow.LEFT,
			],
		)
		# Plain lines: striped, the industries ran into the outliers under
		# them and the sections could not be told apart (the owner, D372).
		line.show_as_row()
		_industry_lines.append(line)
	return _industry_lines[number]


func _show_outlier(index: int, stalk_id: StringName, state: GameState, detail: String) -> void:
	var row: CellRow = _outlier_rows[index]
	var captions: Array[String] = [SURPRISE, DISAPPOINTMENT, DIVIDEND_CUT, DESK_PICK]
	var name: String = String(stalk_id)
	var stalk: StalkState = state.stalk_by_id(stalk_id)
	if stalk != null:
		name = stalk.definition.display_name
	_outlier_ids[index] = stalk_id
	# The line holding the company and the figure: the outlier's own line, or
	# in the narrow layout the one under its caption.
	var line: CellRow = row
	if _narrow:
		# The caption stays even in a year with nothing to show, so the panel
		# keeps one shape; only the line under it is blank.
		row.set_texts([captions[index]])
		line = _outlier_details[index]
		if stalk_id.is_empty():
			line.configure([HALF_INDENT_CHARS, 0, 0])
			line.set_texts(["", "", ""])
		else:
			# A sentence, as in the wide layout: the figure right after the
			# name. The figure is what the line is for, so a name too long
			# for the line gives way to it, and is whole in its tooltip.
			var room: int = HALF_LINE_CHARS - HALF_INDENT_CHARS - TEXT_GAP_CHARS - detail.length()
			var shown: String = _shortened(name, maxi(room, HALF_NAME_AT_LEAST_CHARS))
			line.configure([HALF_INDENT_CHARS, _fitted(shown), 0])
			line.set_texts(["", shown, detail])
			if shown != name:
				line.set_cell_tooltip(1, name)
	else:
		# A sentence: each cell as wide as its own text, the figure the rest.
		var caption: String = "%s:" % captions[index]
		if stalk_id.is_empty():
			caption = ""
			name = ""
			detail = ""
		row.configure([_fitted(caption, CAPTION_GAP_CHARS), _fitted(name), 0])
		row.set_cell_variation(0, &"Faint")
		row.show_as_line(index)
		row.set_texts([caption, name, detail])
	# The company's name opens its page (D345), and the figure, which takes
	# what is left of the line and can run past it (a desk pick's strategies),
	# shows whole as a tooltip only when it is cut off (D344, D345).
	line.set_cell_link(1, not stalk_id.is_empty() and stalk != null)
	line.set_cell_tooltip_when_clipped(figure_cell(), detail if not stalk_id.is_empty() else "")


## The viewer's own margin lines, or nothing (study §12 E).
func _show_margin(change: MarginYearChange, state: GameState) -> void:
	if _margin_rule == null:
		if change == null:
			return
		_margin_rule = Dividers.major()
		add_child(_margin_rule)
		_margin_title = CellRowScene.instantiate()
		add_child(_margin_title)
		_margin_title.configure([0])
		_margin_title.set_cell_variation(0, &"SubHeading")
		_margin_title.set_texts(["YOUR MARGIN ACCOUNT"])
		if not _narrow:
			_margin_title.show_as_row()
			_margin_lines = _line_list()
			add_child(_margin_lines)
		for _line: int in 3:
			var row: CellRow = CellRowScene.instantiate()
			if _narrow:
				add_child(row)
			else:
				_margin_lines.add_child(row)
			if _narrow:
				row.configure([CAPTION_CHARS, COMPANY_CHARS, 0])
				row.set_cell_variation(0, &"Faint")
			_margin_rows.append(row)
	var shown: bool = change != null
	_margin_rule.visible = shown
	_margin_title.visible = shown
	if _margin_lines != null:
		_margin_lines.visible = shown
	for row: CellRow in _margin_rows:
		row.visible = false
	if not shown:
		return

	var lines: Array[PackedStringArray] = []
	if not change.forced_sales.is_empty():
		var sold: PackedStringArray = []
		for sale: MarginYearChange.Sale in change.forced_sales:
			sold.append("%s %d at %d" % [_ticker(sale.stalk_id, state), sale.shares, sale.price])
		lines.append(PackedStringArray([
			"Sold for the margin call", ", ".join(sold),
			"= %s" % Palette.format_money(change.forced_sale_proceeds()),
		]))
	if change.wiped_out:
		lines.append(PackedStringArray([
			"Wiped out", "everything sold",
			"%s written off" % Palette.format_money(change.written_off),
		]))
	else:
		lines.append(PackedStringArray([
			"Margin owed",
			"%s -> %s" % [Palette.format_money(change.owed_before), Palette.format_money(change.owed_after)],
			"+ interest %s" % Palette.format_money(change.interest_added),
		]))
		var verdict: String = "no margin call"
		if change.in_call:
			verdict = "MARGIN CALL: sell %s" % Palette.format_money(change.call_amount)
		lines.append(PackedStringArray([
			"Equity at year end", "%d%% of your stalks" % change.equity_percent, verdict,
		]))
	for index: int in mini(lines.size(), _margin_rows.size()):
		_margin_rows[index].visible = true
		if not _narrow:
			# A sentence, as an outlier is: see `TEXT_GAP_CHARS`.
			lines[index][0] += ":"
			_margin_rows[index].configure([_fitted(lines[index][0], CAPTION_GAP_CHARS), _fitted(lines[index][1]), 0])
			_margin_rows[index].set_cell_variation(0, &"Faint")
			_margin_rows[index].show_as_line(index)
		_margin_rows[index].set_texts(lines[index])
		_margin_rows[index].set_cell_variation(2, &"")
		if change.in_call and index == lines.size() - 1:
			_margin_rows[index].set_cell_variation(2, &"Danger")


## `text`, or its start and "…" when it is longer than `chars`.
static func _shortened(text: String, chars: int) -> String:
	if text.length() <= chars:
		return text
	return text.substr(0, chars - 1) + "…"


## A cell just wide enough for `text` and the gap after it, in characters.
## An empty cell takes no width, so a blank line has no stray gap.
static func _fitted(text: String, gap: int = TEXT_GAP_CHARS) -> int:
	if text.is_empty():
		return 0
	return text.length() + gap


## The board's short code for a row (`board_symbol`), or its id if it is gone.
static func _ticker(stalk_id: StringName, state: GameState) -> String:
	var stalk: StalkState = state.stalk_by_id(stalk_id)
	if stalk == null or stalk.definition == null:
		return String(stalk_id)
	return stalk.definition.board_symbol()


func _desk_detail(digest: YearDigest) -> String:
	var names: PackedStringArray = []
	for strategy: NpcStrategy.Value in digest.desk_pick_strategies:
		names.append(NpcStrategy.name_of(strategy).to_lower())
	if names.is_empty():
		return "%d shares net" % digest.desk_pick_shares
	return Palette.sentence_case("%s buying" % Palette.list_names(names))


func _on_outlier_row_cell_pressed(cell: int, outlier: int) -> void:
	if cell != 1 or _outlier_ids[outlier].is_empty():
		return
	company_requested.emit(_outlier_ids[outlier])


## The line holding outlier `index`'s company and figure: its own line, or in
## the narrow layout the one under its caption. For tests.
func outlier_company_line(index: int) -> CellRow:
	if _narrow:
		return _outlier_details[index]
	return _outlier_rows[index]


## The market line, each industry's cell row and each outlier's line, for tests
## of the shared grid (D344).
func market_row() -> CellRow:
	return _market


## Where each industry's name starts on screen. For tests of the grid.
func industry_lefts() -> Array[float]:
	var lefts: Array[float] = []
	for row: CellRow in _industry_rows.values():
		lefts.append(row.cell_left(0))
	for place: Vector2i in _industry_places.values():
		lefts.append(_industry_lines[place.x].cell_left(place.y))
	return lefts


## The cell of an outlier's line that holds its figure: after the name's gap
## in the wide layout.
func figure_cell() -> int:
	return 2


## The wide layout's title over the outliers, or null in the narrow one. For
## tests.
func focus_title() -> CellRow:
	return _focus_title


## Line `index` of MARGIN ANNOUNCEMENTS as it shows. For tests.
func public_row(index: int) -> CellRow:
	return _public_rows[index]


func outlier_row(index: int) -> CellRow:
	return _outlier_rows[index]


## The heading row, THE YEAR IN REVIEW and the year, so the news panel can
## keep it in view above what scrolls (decisions.md D342). It stays this
## panel's row: `show_digest` still fills it, wherever it is.
func title_row() -> CellRow:
	return _title


## The line for what carries into next year, for tests.
func next_row() -> CellRow:
	return _next


## Every line, for tests.
func lines_text() -> PackedStringArray:
	var lines: PackedStringArray = [_title.line_text()]
	if not _narrow:
		lines.append(_market.line_text())
	lines.append(_next.line_text())
	for row: Node in _industries.get_children():
		lines.append((row as CellRow).line_text())
	for row: CellRow in _industry_lines:
		lines.append(row.line_text())
	if _focus_title != null:
		lines.append(_focus_title.line_text())
	for row: Node in _outliers.get_children():
		lines.append((row as CellRow).line_text())
	if _public_box != null and _public_box.visible:
		lines.append(MarginAnnouncementText.HEADING)
		for row: CellRow in _public_rows:
			if row.visible:
				lines.append(row.line_text())
	if _margin_title != null and _margin_title.visible:
		lines.append(_margin_title.line_text())
		for row: CellRow in _margin_rows:
			if row.visible:
				lines.append(row.line_text())
	return lines
