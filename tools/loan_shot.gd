extends Control
## Renders a picture of the board in the state that is hardest to check by
## hand: year 3, with a loan running and a payment due.
##
## **Why this exists.** The playing screen can be asserted about in tests, but
## some faults are only visible — a caption that does not fit its button, a bar
## that changes height, text clipped mid-sentence. Looking at those used to
## mean building the game, copying it to another machine and playing three
## years. This gets a PNG in about two seconds.
##
## Godot cannot render anything with `--headless`, so this runs the real game
## with **Movie Maker**, which draws frames at a fixed rate and writes each one
## to a numbered file. `--quit-after 12` is a frame count, not seconds.
##
## From the project root, in PowerShell:
##
##     $g = "<path to>\Godot_v4.7.2-stable_win64_console.exe"
##     $dir = "$env:TEMP\stalks_frames"
##     New-Item -ItemType Directory -Force $dir | Out-Null
##     & $g --path . res://tools/loan_shot.tscn --write-movie "$dir\f.png" `
##          --quit-after 12 --fixed-fps 10
##
## The frames land as `f00000001.png` onwards; the last one is the one to look
## at. To photograph a different state, change what `_process` does below.
##
## **Margin** (margin-trading-study.md M4): add `-- --margin=STATE` after the
## other arguments for a StalkleHeads match with a margin account instead, in
## one of the states of the study's §12: `owed` (A: borrowed and bought),
## `dialog` (B), `fresh` (the dialog before borrowing anything), `call` (C: the board in a margin call), `call_dialog` (B2),
## `ready` (D: READY's question in a call), `wipe_ready` (READY's
## wipe-out question, equity 35% and no call), `wiped` (YOU WERE WIPED OUT, after a
## fall that could happen in play), `buy` (the first borrowing BUY's
## question), `review` (E: the year in review after a forced sale) or `capped` (a
## settled call: the boxes cut to the 40% limit, with the dearest box's tooltip
## drawn beside it), `sold` (SOLD FOR THE MARGIN CALL after the year, D312) or
## `holding_tip` (a holding on HOLDINGS with its hover drawn beside it, D310).
##
## **The loans dialog**: add `-- --loans=dialog` instead, for the same loans
## picture with the loan dialog open over it.
##
## This is a developer tool, not part of the game: `tools/` is excluded from the
## export (see `export_presets.cfg`) so none of it ships.

const StageScene: PackedScene = preload("res://src/ui/stage.tscn")

var _stage: Stage

## Movie Maker starts drawing immediately, so the board needs a frame or two to
## exist before anything can be pressed on it.
var _frames: int = 0

## The margin state asked for, or empty for the loans picture.
var _margin: String = ""

## Whether the loans picture has the loan dialog open (`--loans=dialog`).
var _loans_dialog: bool = false

## A drawn tooltip and the control it belongs to, placed once layout has run.
var _tooltip: Control = null
var _tooltip_of: Control = null


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_stage = StageScene.instantiate()
	add_child(_stage)

	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--margin="):
			_margin = arg.trim_prefix("--margin=")
		if arg == "--loans=dialog":
			_loans_dialog = true

	var settings: GameSettings = GameSettings.new()
	if not _margin.is_empty():
		settings.mode = GameMode.Value.STALKLEHEADS
	settings.max_years = 10
	settings.player_count = 1
	settings.loans_enabled = true
	settings.rng_seed = 555
	_stage.game().start_match(settings)


func _process(_delta: float) -> void:
	_frames += 1
	if _tooltip != null:
		var rect: Rect2 = _tooltip_of.get_global_rect()
		_tooltip.global_position = rect.position + Vector2(rect.size.x * 0.5, rect.size.y)
	if _frames != 3:
		return

	var screen: GameplayScreen = _stage.game().current_screen()
	var ready_button: Button = screen.get_node("%ReadyButton")
	if not _margin.is_empty():
		_show_margin(screen, ready_button)
		return

	# Loans only become available from year 2.
	for _step: int in 2:
		ready_button.pressed.emit()

	var session: LocalSession = _stage.game().session()
	session.request_loan(&"p0", LoanRules.max_loan_for(
		session.state().player_by_id(&"p0")
	))

	# A loan taken this year counts as paid, so one more year is what makes a
	# payment fall due and the reminder appear.
	ready_button.pressed.emit()
	if _loans_dialog:
		(screen.get_node("%LoanButton") as Button).pressed.emit()


## One of the margin states (see the header). Year 1, then the state arranged
## through the session as a player would, except a call, which is set directly
## (owing 80% of a holding with no cash), as test_margin_screen.gd does.
func _show_margin(screen: GameplayScreen, ready_button: Button) -> void:
	var session: LocalSession = _stage.game().session()
	ready_button.pressed.emit()
	if screen.news_panel() != null:
		screen.news_panel().close()
	var state: GameState = session.state()
	var player: PlayerState = state.player_by_id(&"p0")
	var dear: StalkState = null
	for row: StalkState in state.stalks:
		if row.is_bankrupt or state.market.company_by_id(row.id) == null:
			continue
		if dear == null or row.price > dear.price:
			dear = row

	if _margin in ["owed", "dialog"]:
		session.request_buy(&"p0", dear.id, player.cash / dear.price)
		session.request_margin_borrow(&"p0", MarginRules.borrowing_room(player, state))
		session.request_buy(&"p0", dear.id, player.cash / dear.price)
	if _margin == "wipe_ready":
		# Owing 65% of a holding with no cash: equity 35%, no call yet.
		player.set_shares(dear.id, 100)
		player.cash = 0
		player.margin_owed = dear.price * 100 * 65 / 100
		player.net_worth = TradeRules.net_worth(player, state)
	if _margin == "wiped":
		# A wipe-out that could happen in play: equity 38%, above the call
		# line, so no year end has yet called or wiped out the player, all in
		# one stalk. With this seed, Boob Tube falls from 103 to 50 in year 2,
		# which takes the holding below what is owed once interest is added.
		# The stalk is named, not the dearest, because the picture depends on
		# that fall; if the seed or the market changes, pick another faller.
		var faller: StalkState = state.stalk_by_id(&"boobtube")
		player.set_shares(faller.id, 100)
		player.cash = 0
		player.margin_owed = faller.price * 100 * 62 / 100
		player.net_worth = TradeRules.net_worth(player, state)
	if _margin == "capped":
		# Called last year and settled this one: holdings 100 shares, cash 50
		# shares' worth, owed 95, so equity is 55% and 37 more keep 40%.
		player.set_shares(dear.id, 100)
		player.cash = dear.price * 50
		player.margin_owed = dear.price * 95
		player.margin_call = true
		player.net_worth = TradeRules.net_worth(player, state)
	if _margin == "holding_tip":
		session.request_buy(&"p0", dear.id, 5)
	if _margin in ["call", "call_dialog", "ready", "review", "sold"]:
		player.set_shares(dear.id, 100)
		player.cash = 0
		player.margin_owed = dear.price * 100 * 80 / 100
		player.margin_call = true
		player.net_worth = TradeRules.net_worth(player, state)
	screen.refresh()

	match _margin:
		"dialog", "call_dialog", "fresh":
			(screen.get_node("%LoanButton") as Button).pressed.emit()
		"ready", "wipe_ready":
			ready_button.pressed.emit()
		"wiped":
			ready_button.pressed.emit()
			(screen.confirm_panel().get_node("%ConfirmButton") as Button).pressed.emit()
		"review":
			ready_button.pressed.emit()
			(screen.confirm_panel().get_node("%ConfirmButton") as Button).pressed.emit()
			# Opened by hand, as clicking the event does, in case this machine
			# has the year's news turned off.
			screen.call("_on_more_requested")
		"sold":
			ready_button.pressed.emit()
			(screen.confirm_panel().get_node("%ConfirmButton") as Button).pressed.emit()
		"holding_tip":
			screen.market_tabs().side_button(SidePanel.Page.HOLDINGS).pressed.emit()
			var holding: HoldingRow = screen.market_tabs().side_panel().holding_row(dear.id)
			_draw_tooltip_of(holding.get_node("%Name"), holding._make_custom_tooltip(holding.tooltip_text) as Control)
		"hint":
			# The quantity boxes with Buy on margin on: the margin maximum in red.
			(screen.get_node("%LoanButton") as Button).pressed.emit()
			screen.loan_panel().buy_on_margin_switch().toggled.emit(true)
			screen.loan_panel().hide_panel()
		"capped":
			_draw_tooltip_of(screen.market_tabs().exchange().row_for(dear.id).trade_box().get_node("%Amount"))
		"buy":
			(screen.get_node("%LoanButton") as Button).pressed.emit()
			screen.loan_panel().buy_on_margin_switch().toggled.emit(true)
			screen.loan_panel().hide_panel()
			var row: CompanyRow = screen.market_tabs().exchange().row_for(dear.id)
			row.type_amount(str(player.cash / dear.price + 1))
			row.press_buy()


## Movie Maker draws no tooltips (nothing hovers), so this draws one: the
## control's own tooltip text in the theme's TooltipPanel and TooltipLabel, where
## a hover just inside its bottom-left corner would put it. `content` is the
## control's own custom tooltip when it builds one (`_make_custom_tooltip`).
func _draw_tooltip_of(target: Control, content: Control = null) -> void:
	var panel: PanelContainer = PanelContainer.new()
	panel.theme_type_variation = &"TooltipPanel"
	if content == null:
		var label: Label = Label.new()
		label.theme_type_variation = &"TooltipLabel"
		label.text = target.tooltip_text
		content = label
	panel.add_child(content)
	# Beside the control, so the game's theme reaches it; drawn on top.
	panel.top_level = true
	panel.z_index = 100
	target.add_child(panel)
	_tooltip = panel
	_tooltip_of = target
