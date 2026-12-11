extends Node
## The layout audit pass of tools/stalkleheads_shot.gd: every StalkleHeads view,
## saved as a 640x360 picture straight from the game's viewport, with every
## visible control's rectangle written beside it, so widths are read off the
## running game and not guessed.
##
## Started by tools/stalkleheads_shot.gd when the run is given `-- --audit
## <folder>`. From the project root, in PowerShell:
##
##     $g = "<path to>\Godot_v4.7.2-stable_win64_console.exe"
##     & $g --path . res://tools/stalkleheads_shot.tscn -- --audit "$env:TEMP\stalks_audit"
##
## For each view it writes `<view>.png` (the picture), `<view>_x3.png` (the
## same, three times the size, nearest pixel) and `<view>.tsv` (one line per
## visible control: depth, class, name, theme variation, x, y, width, height,
## minimum width, text). A developer tool: `tools/` is not exported.

var stage: Stage
var out_dir: String = ""

## "normal" or "worst": worst fills the match with the largest values.
var case: String = "normal"

## Whether to sort the Exchange by PRICE and the company list by SYM first,
## so the pictures show the sort mark (`-- --audit <folder> --sorted`).
var sorted: bool = false

## Margin debt to give the player before one more year, as a percentage of
## what they hold, so the year in review shows its margin sections
## (`-- --audit <folder> --margin --owed 40`). With `--players 4` every
## player gets the debt, each a little less than the one before, so MARGIN
## CALLS has several lines.
var owed_percent: int = 0

## Players to seat beside the local one. A single-player match has one seat,
## so they are added to the state here, in the tool, with test names.
var extra_players: int = 0

## With `--owed`: play one more year without anybody answering their call,
## so the review shows forced sales, and the last player is wiped out.
var forced: bool = false

## `--long-names`: the extra players get names of the longest length the
## game allows (16), and the first of them the largest net worth.
var long_names: bool = false

## `--years N`: how many years to play before the pictures (6 if not given).
var years: String = "6"

## `--company TICKER`: the company the COMPANY tab pictures show.
var company: String = ""


## `--news-on`: the run reads its settings from a file that does not exist, so
## every setting is at its default and the NEWS panel opens at a year's turn
## whatever this machine's own settings say. The first shot, `year_turn_news`,
## is then the panel as the turn opened it. The machine's file is not touched.
var news_on: bool = false

## A settings file nobody writes: reading it gives the defaults.
const NO_SETTINGS: String = "user://shot_tool_no_settings.cfg"


func run() -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	if news_on:
		UserSettings.file_path = NO_SETTINGS
	var game: Main = stage.game()
	for _frame: int in 4:
		await get_tree().process_frame
	var screen: GameplayScreen = game.current_screen() as GameplayScreen
	var session: GameSession = game.session()
	var me: StringName = session.local_player_id()
	for index: int in extra_players:
		var player_name: String = "Player %d" % (index + 2)
		if long_names:
			player_name = "LongPlayerName%02d" % (index + 2)
		session.state().players.append(PlayerState.new(
			StringName("extra%d" % index),
			player_name,
			session.state().settings.starting_cash,
		))
		if long_names and index == 0:
			session.state().players[-1].cash = 2000000000
	for _year: int in int(years):
		_ready_all(session)
	var companies: Array[CompanyState] = session.state().market.companies
	session.request_buy(me, companies[0].id, 5)
	session.request_buy(me, companies[7].id, 12)
	session.request_buy(me, companies[3].id, 3)
	if case == "worst":
		var player: PlayerState = session.state().player_by_id(me)
		for company: CompanyState in companies:
			player.set_shares(company.id, 999999)
		player.cash = 2000000000
		session.set_ready(me, true)
	if owed_percent > 0:
		var percent: int = owed_percent
		if forced:
			# The local player the least in debt, so the forced sale is
			# enough and no wipe-out dialog covers the review.
			percent = owed_percent - 12
		for debtor: PlayerState in session.state().players:
			if debtor.id != me:
				session.request_buy(debtor.id, companies[0].id, 5)
				session.request_buy(debtor.id, companies[7].id, 12)
				session.request_buy(debtor.id, companies[3].id, 3)
			var held_value: int = 0
			for stalk_id: StringName in debtor.held_stalk_ids():
				held_value += debtor.shares_of(stalk_id) * session.state().stalk_by_id(stalk_id).price
			debtor.margin_owed = held_value * percent / 100
			percent -= 3
			if forced and debtor.id == me:
				percent = owed_percent
		_ready_all(session)
		if forced:
			var last: PlayerState = session.state().players[session.state().players.size() - 1]
			last.margin_owed *= 2
			_ready_all(session)
	# The NEWS panel as the year's turn opened it, before anything closes it.
	if news_on:
		await _shot(screen, "year_turn_news")
	screen.news_panel().close()
	await _settle()
	var tabs: MarketTabs = screen.market_tabs()
	if sorted:
		tabs.select_tab(MarketTabs.Tab.EXCHANGE)
		(tabs.exchange().get_node("%HeaderSlot").get_child(0) as CompanyRow).sort_requested.emit(CompanyRow.SORT_PRICE)
		tabs.company_picker().press_heading(0)
		await _settle()

	await _shot(screen, "exchange_holdings")
	tabs.side_button(SidePanel.Page.RANKINGS).pressed.emit()
	await _shot(screen, "exchange_rankings")
	tabs.side_button(SidePanel.Page.DESK).pressed.emit()
	await _shot(screen, "exchange_desk")
	tabs.side_button(SidePanel.Page.HOLDINGS).pressed.emit()

	tabs.select_tab(MarketTabs.Tab.MARKET)
	await _shot(screen, "market")
	tabs.side_button(SidePanel.Page.HOLDINGS).pressed.emit()
	await _shot(screen, "market_holdings")

	tabs.select_tab(MarketTabs.Tab.INDUSTRIES)
	await _shot(screen, "industries")
	tabs.side_button(SidePanel.Page.HOLDINGS).pressed.emit()
	await _shot(screen, "industries_holdings")

	tabs.side_button(SidePanel.Page.HOLDINGS).pressed.emit()
	tabs.select_tab(MarketTabs.Tab.MARKET)
	await _settle()
	var market_tab: MarketTab = tabs.market_tab()
	var right_scroll: ScrollContainer = market_tab.review().get_parent().get_parent() as ScrollContainer
	right_scroll.scroll_vertical = int(market_tab.review().position.y)
	await _shot(screen, "market_review")
	right_scroll.scroll_vertical = 10000
	await _shot(screen, "market_review_end")

	var shown_company: StringName = companies[0].id
	for stalk: StalkState in session.state().stalks:
		if String(stalk.definition.ticker) == company:
			shown_company = stalk.id
	tabs.show_company(shown_company)
	await _shot(screen, "company")
	tabs.company_tab().pick_button().pressed.emit()
	await _shot(screen, "company_picker")
	tabs.company_tab().pick_button().pressed.emit()
	for scroll: Node in tabs.company_tab().find_children("*", "ScrollContainer", true, false):
		(scroll as ScrollContainer).scroll_vertical = 10000
	await _shot(screen, "company_scrolled")

	tabs.select_tab(MarketTabs.Tab.MESSAGES)
	await _shot(screen, "messages")
	tabs.select_tab(MarketTabs.Tab.MUSIC)
	await _shot(screen, "music")

	# `--worst` only: the Market tab with the P/E's change at the largest the
	# game produced in 300 seeded matches of 20 years, +41.1 (decisions.md
	# D393), to show a five-character change in its six-character cell. Typed
	# into that one cell; nothing else on the tab is altered.
	if case == "worst":
		tabs.select_tab(MarketTabs.Tab.MARKET)
		right_scroll.scroll_vertical = 0
		for row: Node in market_tab.get_node("%Stats").get_children():
			if row is CellRow and (row as CellRow).cell_text(0) == "Market P/E":
				(row as CellRow).set_cell(2, "+41.1")
		await _shot(screen, "market_largest_pe_change")

	tabs.select_tab(MarketTabs.Tab.EXCHANGE)
	screen.get_node("%EventFlavour").more_requested.emit()
	await _shot(screen, "year_digest")
	get_tree().quit()


func _ready_all(session: GameSession) -> void:
	for player: PlayerState in session.state().players:
		session.set_ready(player.id, true)


func _settle() -> void:
	for _frame: int in 4:
		await get_tree().process_frame


func _shot(screen: Control, view: String) -> void:
	await _settle()
	await RenderingServer.frame_post_draw
	var image: Image = stage.game_viewport().get_texture().get_image()
	image.save_png(out_dir.path_join(view + ".png"))
	var big: Image = image.duplicate()
	big.resize(image.get_width() * 3, image.get_height() * 3, Image.INTERPOLATE_NEAREST)
	big.save_png(out_dir.path_join(view + "_x3.png"))
	var lines: PackedStringArray = ["depth\tclass\tname\tvariation\tx\ty\tw\th\tmin_w\ttext"]
	_dump(screen, 0, lines)
	var file: FileAccess = FileAccess.open(out_dir.path_join(view + ".tsv"), FileAccess.WRITE)
	file.store_string("\n".join(lines) + "\n")
	file.close()


func _dump(node: Node, depth: int, lines: PackedStringArray) -> void:
	var control: Control = node as Control
	if control != null:
		if not control.visible:
			return
		var rect: Rect2 = control.get_global_rect()
		var text: String = ""
		if control is Label:
			text = (control as Label).text
		elif control is Button:
			text = (control as Button).text
		elif control is LineEdit:
			text = (control as LineEdit).text + "|" + (control as LineEdit).placeholder_text
		lines.append("%d\t%s\t%s\t%s\t%d\t%d\t%d\t%d\t%d\t%s" % [
			depth, control.get_class(), control.name, control.theme_type_variation,
			int(rect.position.x), int(rect.position.y), int(rect.size.x), int(rect.size.y),
			int(control.get_combined_minimum_size().x), text.replace("\n", " ").left(40),
		])
	for child: Node in node.get_children():
		_dump(child, depth + 1, lines)
