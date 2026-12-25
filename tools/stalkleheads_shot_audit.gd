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
## `--seed N` (read by tools/stalkleheads_shot.gd): another match than the usual
## one. A failed company's page (D405): `--seed 708 --years 6 --company MAFIA`
## fails with no revenue left, `--seed 713 --years 5 --company MONO` on price.
## The index fund's page (D406): `--company MUTLX` adds `company_fund_price`, its
## PRICE chart, and `company_fund_list`, scrolled to COMPANIES IN THE FUND, then
## `company_fund_list_sym` and `company_fund_list_price`, the list sorted by a
## click on SYM and on PRICE (D408). The fund's price splits in year 5 of
## `--seed 705` (D409). The player holds four of the fund in that run, so
## HOLDINGS shows its ticker.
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
	if String(session.state().stalk_by_id(EarningsMarket.INDEX_ID).definition.ticker) == company:
		session.request_buy(me, EarningsMarket.INDEX_ID, 4)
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
	await _tip_shot(screen, "tip_dividend", TermTips.DIVIDEND)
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
	# THIS YEAR'S NEWS from its title down: the headline, the text, what it did
	# and the short squeeze, which the unscrolled frame cuts off.
	var news_title: Control = market_tab.get_node("%Headline").get_parent().get_node("NewsTitle") as Control
	right_scroll.scroll_vertical = int(news_title.position.y)
	await _shot(screen, "market_news")
	right_scroll.scroll_vertical = int(market_tab.review().position.y)
	await _shot(screen, "market_review")
	right_scroll.scroll_vertical = 10000
	await _shot(screen, "market_review_end")
	right_scroll.scroll_vertical = 0
	await _tip_shot(screen, "tip_bond_rate", TermTips.RISK_FREE)
	# Each current whisper's source and its tooltip (D306), by its place.
	var whispers: Array[WhisperRow] = market_tab.whisper_rows()
	for index: int in whispers.size():
		if whispers[index].is_visible_in_tree():
			await _tip_shot(screen, "tip_whisper_source_%d" % index, whispers[index].source_tooltip())

	var shown_company: StringName = companies[0].id
	for stalk: StalkState in session.state().stalks:
		if String(stalk.definition.ticker) == company:
			shown_company = stalk.id
	tabs.show_company(shown_company)
	await _shot(screen, "company")
	# The bond's page has one chart, RATE.
	if shown_company == EarningsMarket.BOND_ID:
		tabs.company_tab().select_view(CompanyTab.View.RATE)
		await _shot(screen, "company_rate")
		tabs.company_tab().select_view(CompanyTab.View.TABLE)
	# The index fund's page has one chart, PRICE (D406).
	if shown_company == EarningsMarket.INDEX_ID:
		tabs.company_tab().select_view(CompanyTab.View.PRICE)
		await _shot(screen, "company_fund_price")
		tabs.company_tab().select_view(CompanyTab.View.TABLE)
		# The list of companies in the fund, from its heading.
		var fund_list: Control = tabs.company_tab().get_node("%FundSection") as Control
		_scroll_company(tabs, int(fund_list.position.y))
		await _shot(screen, "company_fund_list")
		# (D408) The list sorted by a clicked heading: SYM, then PRICE.
		tabs.company_tab().fund_company_rows()[0].cell_pressed.emit(CompanyTab.FUND_LIST_SYM)
		await _shot(screen, "company_fund_list_sym")
		tabs.company_tab().fund_company_rows()[0].cell_pressed.emit(CompanyTab.FUND_LIST_PRICE)
		await _shot(screen, "company_fund_list_price")
		tabs.company_tab().fund_company_rows()[0].cell_pressed.emit(CompanyTab.FUND_LIST_SHARE)
		_scroll_company(tabs, 0)
	# A failed company's charts stop at the year it failed (D405).
	if MarketReadouts.failed_in_year(session.state(), shown_company) >= 0:
		tabs.company_tab().select_view(CompanyTab.View.PRICE)
		await _shot(screen, "company_failed_price")
		tabs.company_tab().select_view(CompanyTab.View.SALES)
		await _shot(screen, "company_failed_sales")
		tabs.company_tab().select_view(CompanyTab.View.TABLE)
	await _tip_shot(screen, "tip_regime", TermTips.REGIME)
	await _tip_shot(screen, "tip_multiple", TermTips.LEDGER_MULTIPLE)
	tabs.company_tab().pick_button().pressed.emit()
	await _shot(screen, "company_picker")
	tabs.company_tab().pick_button().pressed.emit()
	for scroll: Node in tabs.company_tab().find_children("*", "ScrollContainer", true, false):
		(scroll as ScrollContainer).scroll_vertical = 10000
	await _shot(screen, "company_scrolled")
	await _tip_shot(screen, "tip_multiple", TermTips.LEDGER_MULTIPLE)
	await _distress_shots(screen, tabs, session.state(), shown_company)

	tabs.select_tab(MarketTabs.Tab.MESSAGES)
	await _shot(screen, "messages")
	tabs.select_tab(MarketTabs.Tab.MUSIC)
	await _shot(screen, "music")
	# LO-FI with one readout, then both, at a single digit (D457). Not saved.
	for rate: int in [LoFiRules.CLEAN_RATE_KHZ, LoFiRules.RATES_KHZ[-1]]:
		Audio._apply_lofi(true, 8, rate)
		Audio.music_lofi_changed.emit()
		await _shot(screen, "music_lofi_8_bit_%d_khz" % rate)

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
	await _tip_shot(screen, "tip_momentum", TermTips.SENTIMENT)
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


## A frame with a tooltip drawn, named `view`: the tooltip of the first control
## on screen whose tooltip is `text`. Nothing hovers in this tool, so the
## tooltip is drawn as `tools/loan_shot.gd` draws one: the text in the Theme's
## TooltipPanel and TooltipLabel, under the control, moved only as far as it
## takes to stay inside the picture. Writes nothing when no such control is on
## screen.
## The Company page of the first company that is in DISTRESS and still
## trading: `company_distress`, its regime tooltip (`tip_regime_distress`) and
## the page scrolled to its news (`company_distress_scrolled`). Nothing when no
## company is in DISTRESS. The page is put back on `back` afterwards.
func _distress_shots(screen: Control, tabs: MarketTabs, state: GameState, back: StringName) -> void:
	var found: StringName = &""
	for company: CompanyState in state.market.companies:
		if found == &"" and MarketReadouts.regime_caption(state, company).begins_with("DISTRESS"):
			found = company.id
	if found == &"":
		return
	tabs.show_company(found)
	_scroll_company(tabs, 0)
	await _shot(screen, "company_distress")
	await _tip_shot(screen, "tip_regime_distress", TermTips.REGIME)
	_scroll_company(tabs, 10000)
	await _shot(screen, "company_distress_scrolled")
	tabs.show_company(back)
	_scroll_company(tabs, 10000)
	await _settle()


func _scroll_company(tabs: MarketTabs, to: int) -> void:
	for scroll: Node in tabs.company_tab().find_children("*", "ScrollContainer", true, false):
		(scroll as ScrollContainer).scroll_vertical = to


func _tip_shot(screen: Control, view: String, text: String) -> void:
	await _settle()
	var target: Control = _shown_with_tooltip(screen, text)
	if target == null:
		return
	var panel: PanelContainer = PanelContainer.new()
	panel.theme_type_variation = &"TooltipPanel"
	var label: Label = Label.new()
	label.theme_type_variation = &"TooltipLabel"
	# The control's own text: wrapped by `TermTips.fit` as it was set, and with
	# whatever the control added after it, which is what a hover shows.
	label.text = target.tooltip_text
	panel.add_child(label)
	panel.top_level = true
	panel.z_index = 100
	target.add_child(panel)
	await _settle()
	var rect: Rect2 = target.get_global_rect()
	var picture: Vector2 = Vector2(stage.game_viewport().get_visible_rect().size)
	var at: Vector2 = rect.position + Vector2(0.0, rect.size.y)
	at.x = clampf(at.x, 0.0, maxf(0.0, picture.x - panel.size.x))
	if at.y + panel.size.y > picture.y:
		at.y = rect.position.y - panel.size.y
	panel.global_position = at.round()
	await _shot(screen, view)
	target.remove_child(panel)
	panel.queue_free()


## The first control under `node` that is shown, inside the picture, and whose
## tooltip starts with `text`, however either was wrapped; null when there is
## none.
func _shown_with_tooltip(node: Node, text: String) -> Control:
	if node is Control:
		var control: Control = node as Control
		var picture: Rect2 = stage.game_viewport().get_visible_rect()
		if (
			control.tooltip_text.replace("\n", " ").begins_with(text.replace("\n", " "))
			and control.is_visible_in_tree()
			and picture.encloses(control.get_global_rect())
		):
			return control
	for child: Node in node.get_children():
		var found: Control = _shown_with_tooltip(child, text)
		if found != null:
			return found
	return null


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
