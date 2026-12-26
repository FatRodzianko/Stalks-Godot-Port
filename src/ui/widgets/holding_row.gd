class_name HoldingRow
extends PanelContainer
## One of the player's positions on the Your Stalks board.
##
## Columns match the original: name of stalk, number owned, and the sell control.
## The price is not repeated here — it is on the Available Stalks board.
##
## **StalkleHeads' HOLDINGS panel uses this row too**, made compact
## (`set_compact`): the ticker in place of the name, so it fits the panel, and no
## ALL button (decisions.md D184). Clicking the ticker asks for the company's
## page (`info_requested`); the base board does not listen for it.


signal sell_requested(stalk_id: StringName, shares: int)
signal amount_changed(stalk_id: StringName, shares: int)
signal sell_all_requested(stalk_id: StringName)

## The name was clicked. Only StalkleHeads' panel listens.
signal info_requested(stalk_id: StringName)


@onready var _name_label: MarqueeLabel = %Name
@onready var _owned_label: Label = %Owned
@onready var _amount_field: LineEdit = %Amount
@onready var _sell_button: Button = %SellButton
@onready var _sell_all_button: Button = %SellAllButton

var _stalk_id: StringName = &""
var _is_header: bool = false
var _compact: bool = false

## What the hover shows (D310): the full name and the year's move, kept so the
## tooltip can be built with the move in colour (D314).
var _full_name: String = ""
var _year_move: float = NAN

## What the holding cost and how it has done (D458), for the hover too. Null
## when there is no record of it.
var _figures: PerformanceReadouts.Figures = null


func _ready() -> void:
	_sell_button.pressed.connect(_on_sell_pressed)
	_sell_all_button.pressed.connect(_on_sell_all_pressed)
	_sell_all_button.tooltip_text = TermTips.fit("Sell every stalk you hold of this company")
	_amount_field.text_changed.connect(_on_amount_changed)
	_amount_field.text_submitted.connect(_on_amount_submitted)
	_name_label.gui_input.connect(_on_name_input)
	_name_label.mouse_entered.connect(_on_name_mouse_entered)
	_name_label.mouse_exited.connect(_on_name_mouse_exited)


## The panel's version: ticker for name, HELD for OWNED, no ALL. Call before
## `configure_as_header` or the first `display`.
func set_compact() -> void:
	_compact = true
	_sell_all_button.visible = false


func configure_as_header() -> void:
	_is_header = true
	theme_type_variation = &"HeaderCard"

	_name_label.set_full_text("SYM" if _compact else "NAME")
	_owned_label.text = "HELD" if _compact else "OWNED"
	for label: Label in [_name_label, _owned_label]:
		label.theme_type_variation = &"Faint"
		label.autowrap_mode = TextServer.AUTOWRAP_WORD

	_amount_field.editable = false
	_amount_field.text = ""
	_amount_field.placeholder_text = ""
	_amount_field.theme_type_variation = &"HeaderField"
	_sell_button.disabled = true
	_sell_button.text = "SELL"
	_sell_button.focus_mode = Control.FOCUS_NONE
	_sell_all_button.visible = false


## `year_move` is the holding's move over the last year, in percent
## (`MarketReadouts.year_move_percent`), or NAN before the first year ends.
## `figures` is what it cost and how it has done (`PerformanceReadouts.of_stalk`).
func display(
	stalk: StalkState, shares_held: int, year_move: float = NAN,
	figures: PerformanceReadouts.Figures = null,
) -> void:
	if _is_header:
		return
	_stalk_id = stalk.id
	# The full name is shown, and scrolls on hover when it does not fit. The
	# compact row shows the ticker. Either way, hovering the row gives the full
	# name and the year's move (D310).
	if _compact:
		_name_label.set_full_text(String(stalk.definition.ticker))
	else:
		_name_label.set_full_text(stalk.definition.display_name)
	_full_name = stalk.definition.display_name
	_year_move = year_move
	_figures = figures
	tooltip_text = TermTips.fit(hover_text(_full_name, year_move, figures))
	# Empty, so hovering the name falls through to the row's coloured tooltip:
	# the name lets the mouse pass (MarqueeLabel), and Godot asks the first
	# control up the tree that has tooltip text to build the tooltip (D314).
	_name_label.tooltip_text = ""
	_owned_label.text = str(shares_held)
	# Just the number — the field is too narrow for "max N" plus more than three
	# digits. The word lives in the tooltip.
	_amount_field.placeholder_text = str(shares_held)
	_amount_field.tooltip_text = TermTips.fit("Most you can sell: %d" % shares_held)


## What hovering a holding shows: the company's full name, and under it the
## year's move ("+21%") when there has been a year, then what was paid and the
## gain (D458). Static, for tests.
static func hover_text(
	full_name: String, year_move: float, figures: PerformanceReadouts.Figures = null,
) -> String:
	var lines: PackedStringArray = [full_name]
	if not is_nan(year_move):
		lines.append(Palette.format_percent_change(year_move))
	if figures != null and figures.is_open():
		lines.append(paid_text(figures))
		lines.append(gain_text(figures))
	return "\n".join(lines)


## "Paid $105.3 each": the average paid for the stalks still held.
static func paid_text(figures: PerformanceReadouts.Figures) -> String:
	return "Paid $%s each" % Palette.format_decimal(figures.average_cost(), 1)


## "+$210 (+18%)": worth less cost, in dollars and as a share of the cost.
static func gain_text(figures: PerformanceReadouts.Figures) -> String:
	return "%s (%s)" % [
		Palette.format_money_change(figures.gain()),
		Palette.format_percent_change(figures.gain_percent()),
	]


## Godot calls this to build the hover. The move gets its own line in
## green, red or faint, as the board's CHG column colours it (D314). Before the
## first year there is no move, and the plain tooltip is used.
func _make_custom_tooltip(_for_text: String) -> Object:
	if _is_header or is_nan(_year_move):
		return null
	return hover_tooltip(_full_name, _year_move, _figures)


## The coloured hover: the name in the tooltip's own colour, then the move in
## `Palette.for_percent`, then what was paid and the gain, colored by its sign
## (D458). Static, for tests and `tools/loan_shot.gd`.
static func hover_tooltip(
	full_name: String, year_move: float, figures: PerformanceReadouts.Figures = null,
) -> Control:
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	_add_hover_line(box, "Name", TermTips.fit(full_name))
	var move_line: Label = _add_hover_line(box, "Move", Palette.format_percent_change(year_move))
	move_line.add_theme_color_override("font_color", Palette.for_percent(year_move))
	if figures != null and figures.is_open():
		_add_hover_line(box, "Paid", paid_text(figures))
		var gain_line: Label = _add_hover_line(box, "Gain", gain_text(figures))
		gain_line.add_theme_color_override("font_color", Palette.for_change(figures.gain()))
	return box


static func _add_hover_line(box: VBoxContainer, node_name: String, text: String) -> Label:
	var line: Label = Label.new()
	line.name = node_name
	line.theme_type_variation = &"TooltipLabel"
	line.text = text
	box.add_child(line)
	return line


func set_trading_open(is_open: bool) -> void:
	if _is_header:
		return
	_amount_field.editable = is_open
	_sell_button.disabled = not is_open
	_sell_all_button.disabled = not is_open


func set_sell_blocked(reason: String) -> void:
	if _is_header:
		return
	var blocked: bool = not reason.is_empty()
	_sell_button.disabled = blocked
	_sell_button.tooltip_text = TermTips.fit(reason)
	_amount_field.theme_type_variation = (
		&"InvalidLineEdit" if blocked and not _amount_field.text.is_empty() else &""
	)


func shares_entered() -> int:
	return _amount_field.text.strip_edges().to_int()


func clear_amount() -> void:
	if _is_header:
		return
	_amount_field.text = ""
	_amount_field.theme_type_variation = &""


func stalk_id() -> StringName:
	return _stalk_id


func _on_sell_pressed() -> void:
	if not _is_header:
		sell_requested.emit(_stalk_id, shares_entered())


## Whether the row is lit because the mouse is on its symbol. For tests.
func is_lit() -> bool:
	return theme_type_variation == &"CardHover"


## The panel's row lights, whole, while the mouse is on its symbol, which a
## click opens the company from: as the Exchange's rows do (D424, D425). It
## keeps the plain cursor.
func _on_name_mouse_entered() -> void:
	if _compact and not _is_header:
		theme_type_variation = &"CardHover"


func _on_name_mouse_exited() -> void:
	if _compact and not _is_header:
		theme_type_variation = &"Card"


func _on_name_input(event: InputEvent) -> void:
	if _is_header:
		return
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		info_requested.emit(_stalk_id)


func _on_sell_all_pressed() -> void:
	if not _is_header:
		sell_all_requested.emit(_stalk_id)


func _on_amount_changed(_text: String) -> void:
	if not _is_header:
		amount_changed.emit(_stalk_id, shares_entered())


func _on_amount_submitted(_text: String) -> void:
	if not _is_header and not _sell_button.disabled:
		sell_requested.emit(_stalk_id, shares_entered())
