extends Node
## The margin panels pass of tools/stalkleheads_shot.gd: every dialog a margin
## account can put over the StalkleHeads board, saved as a 640x360 picture
## straight from the game's viewport and again three times the size.
##
## These are awkward to reach by playing (a margin call, a forced sale, a
## wipe-out) and harder still to reach with a lot in them, so the tool sets
## the player's account to each state and lets the game's own screen open
## the dialog. `--stress` gives the player every company and large share
## counts, so each dialog holds the most it can.
##
## Started by tools/stalkleheads_shot.gd when the run is given `-- --panels
## <folder>`. From the project root, in PowerShell:
##
##     $g = "<path to>\Godot_v4.7.2-stable_win64_console.exe"
##     & $g --path . res://tools/stalkleheads_shot.tscn -- --panels "$env:TEMP\stalks_panels"
##     & $g --path . res://tools/stalkleheads_shot.tscn -- --panels "$env:TEMP\stalks_panels_stress" --stress
##     & $g --path . res://tools/stalkleheads_shot.tscn -- --panels "$env:TEMP\stalks_panels_huge" --huge
##
## A developer tool: `tools/` is not exported.

## Shares of each company in the stressed case, and how many in the plain one.
const STRESS_SHARES: int = 99999
const PLAIN_SHARES: Array[int] = [5, 12, 3]
## Shares of each of those companies in the huge case (`--huge`): figures far
## too long for any column, to see them shortened (D377).
const HUGE_SHARES: int = 69000000000

## What the stressed account owes, as a percent of its stalks, when in a call.
const STRESS_CALLED_PERCENT: int = 96

const MarginSalePanelScene: PackedScene = preload("res://src/ui/widgets/margin_sale_panel.tscn")
const WipeOutPanelScene: PackedScene = preload("res://src/ui/widgets/wipe_out_panel.tscn")

var stage: Stage
var out_dir: String = ""
var stress: bool = false
var huge: bool = false

var _screen: GameplayScreen
var _session: GameSession
var _me: StringName


func run() -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	var game: Main = stage.game()
	await _settle()
	_screen = game.current_screen() as GameplayScreen
	_session = game.session()
	_me = _session.local_player_id()
	for _year: int in 3:
		_session.set_ready(_me, true)
	_screen.news_panel().close()
	_hold_stalks()
	var player: PlayerState = _session.state().player_by_id(_me)

	# The MARGIN dialog with nothing owed, then owing well inside the limit.
	_owe_percent(player, 0)
	_screen.loan_panel().show_panel()
	await _shot("1_margin_dialog_nothing_owed")
	_owe_percent(player, 30)
	_screen.loan_panel().show_panel()
	await _shot("2_margin_dialog_owing")
	_screen.loan_panel().hide_panel()

	# The first BUY that borrows.
	var stalk: StalkState = _session.state().stalks[1]
	var shares: int = PLAIN_SHARES[0]
	if stress:
		shares = STRESS_SHARES
	_owe_percent(player, 0)
	_screen.call("_ask_about_borrowing", stalk.id, shares, TradeRules.purchase_cost(stalk, shares) - player.cash)
	await _shot("3_question_buy_on_margin")
	_screen.margin_buy_confirm().hide_panel()

	# READY one bad year from a wipe-out: between the call and clearing lines.
	_owe_percent(player, 100 - (MarginRules.CALL_BELOW_PERCENT + MarginRules.CLEAR_AT_PERCENT) / 2)
	_press_ready()
	await _shot("4_question_ready_near_a_wipe_out")
	_screen.confirm_panel().hide_panel()

	# In a margin call: the dialog, then READY's question.
	var called_percent: int = 100 - MarginRules.CALL_BELOW_PERCENT + 10
	if stress:
		# Deep in the call, so the sale takes most of the holdings and its
		# list is as long as a list gets.
		called_percent = STRESS_CALLED_PERCENT
	_owe_percent(player, called_percent)
	_screen.loan_panel().show_panel()
	await _shot("5_margin_dialog_in_a_call")
	_screen.loan_panel().hide_panel()
	_press_ready()
	await _shot("6_question_ready_with_a_margin_call")

	# Ready anyway: the year sells for the call.
	(_screen.confirm_panel().get_node("%ConfirmButton") as Button).pressed.emit()
	await _settle()
	_screen.news_panel().close()
	await _settle()
	var sale: MarginYearChange = YearDigest.for_latest_year(_session.state()).margin_for(_me)
	if sale != null and not sale.forced_sales.is_empty() and not sale.wiped_out:
		# The screen shows it only where "Show what a margin call sold" is
		# on, which is a setting of the machine; the tool shows it always.
		var sale_panel: MarginSalePanel = _screen.margin_sale_panel()
		if sale_panel == null:
			sale_panel = MarginSalePanelScene.instantiate()
			_screen.add_child(sale_panel)
		sale_panel.show_report(sale, _session.state())
		await _shot("7_what_the_margin_call_sold")
		sale_panel.hide_panel()
	else:
		print("panels: no forced sale to show")

	# Owing more than everything is worth, with no call open, so nothing is
	# sold first: the year end wipes the player out.
	_hold_stalks()
	_owe_percent(player, 125, false)
	_session.set_ready(_me, true)
	await _settle()
	_screen.news_panel().close()
	await _settle()
	var wiped: MarginYearChange = YearDigest.for_latest_year(_session.state()).margin_for(_me)
	if wiped != null and wiped.wiped_out:
		var wipe_panel: WipeOutPanel = _screen.wipe_out_panel()
		if wipe_panel == null:
			wipe_panel = WipeOutPanelScene.instantiate()
			_screen.add_child(wipe_panel)
		wipe_panel.show_report(wiped, _session.state())
		await _shot("8_you_were_wiped_out")
	else:
		print("panels: no wipe-out to show")

	# A match started with mistakes in the news and chat (D440): in memory
	# only, in the loaded files every new match reads.
	var news: NewsBook = load("res://src/data/news/market.tres")
	var chat: NpcChatBook = load("res://src/data/chat/growth.tres")
	var mistakes: int = 1
	if stress:
		mistakes = 8
	for index: int in mistakes:
		news.market_news[index].headline = "{comapny} is up"
		chat.lines[index].text = "Hi {plyer}"
	game.start_match(_session.state().settings)
	await _shot("9_news_and_chat_problems")
	get_tree().quit()


## The stalks the pictures are taken with, and no cash, so what is owed
## against them is the whole of the account.
func _hold_stalks() -> void:
	var player: PlayerState = _session.state().player_by_id(_me)
	var stalks: Array[StalkState] = _session.state().stalks
	for index: int in stalks.size():
		var shares: int = 0
		if stress:
			shares = STRESS_SHARES
		elif huge and index < PLAIN_SHARES.size():
			shares = HUGE_SHARES
		elif index < PLAIN_SHARES.size():
			shares = PLAIN_SHARES[index]
		player.set_shares(stalks[index].id, shares)
	player.cash = 0
	player.net_worth = TradeRules.net_worth(player, _session.state())
	_session.player_changed.emit(_me)
	_screen.refresh()


## Sets what the player owes to `percent` of what their stalks are worth.
func _owe_percent(player: PlayerState, percent: int, called: bool = true) -> void:
	var held: int = 0
	for stalk_id: StringName in player.held_stalk_ids():
		held += player.shares_of(stalk_id) * _session.state().stalk_by_id(stalk_id).price
	player.margin_owed = held * percent / 100
	# A call is opened at a year end; the tool opens it here, so the dialogs
	# of a called account can be shown without playing the year that calls.
	player.margin_call = called and percent > 100 - MarginRules.CALL_BELOW_PERCENT
	player.net_worth = TradeRules.net_worth(player, _session.state())
	_session.player_changed.emit(_me)
	_screen.refresh()


func _press_ready() -> void:
	(_screen.get_node("%ReadyButton") as Button).pressed.emit()


func _settle() -> void:
	for _frame: int in 4:
		await get_tree().process_frame


func _shot(view: String) -> void:
	await _settle()
	await RenderingServer.frame_post_draw
	var image: Image = stage.game_viewport().get_texture().get_image()
	image.save_png(out_dir.path_join(view + ".png"))
	var big: Image = image.duplicate()
	big.resize(image.get_width() * 3, image.get_height() * 3, Image.INTERPOLATE_NEAREST)
	big.save_png(out_dir.path_join(view + "_x3.png"))
