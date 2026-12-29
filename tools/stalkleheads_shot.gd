extends Control
## Renders the StalkleHeads tabs, one after another, so the layout can be looked
## at rather than only asserted about: the Exchange (with two holdings), the
## Market tab with the side panel's HOLDINGS page opened, Industries, and the
## Company tab with its COMPANIES list opened, then the year digest. A seeded
## solo match, six years in.
##
## Runs the real game with Movie Maker, as tools/loan_shot.gd explains. From
## the project root, in PowerShell:
##
##     $g = "<path to>\Godot_v4.7.2-stable_win64_console.exe"
##     $dir = "$env:TEMP\stalks_frames"
##     New-Item -ItemType Directory -Force $dir | Out-Null
##     & $g --path . res://tools/stalkleheads_shot.tscn --write-movie "$dir\f.png" `
##          --quit-after 85 --fixed-fps 10
##
## Frames 6, 11, 16, 21 and 26 are the five pictures (`f00000006.png` and so
## on). Then the Company tab's five charts (decisions.md D188): frames 31
## (PRICE), 36 (SALES), 41 (MARGIN), 46 (PER SHARE) and 51 (P/E). Frame 56 is
## the Market tab with the side panel closed, the year in review on its right
## (D189), and frame 61 the same scrolled to the bottom of the right half.
## Frame 66 is the Company tab, on a company the desk traded, scrolled to its NEWS and NPC ACTIVITY, each
## trader's chatter under its line, and frame 70 the side panel's DESK page
## scrolled to the bottom of its CHATTER (phase S8). Frame 76 is the Market tab with its
## whispers and their sources, and frame 81 its whisper history open over the
## right half (decisions.md D205). Frame 86 is the Exchange scrolled to the
## bond and the index, frame 91 the bond's own page and frame 98 a company's
## page scrolled to its earnings yield against the risk-free rate (D389); run
## with `--quit-after 100` for these. Frame 104 is the Market tab with the DESK
## page scrolled to its CHATTER heading, each desk that said one thing as one
## entry and every ticker underlined as a link (D442); run with
## `--quit-after 106` for it. `-- --performance <folder>` is the
## PERFORMANCE tab (tools/stalkleheads_shot_performance.gd). A developer tool: `tools/` is not exported.

const StageScene: PackedScene = preload("res://src/ui/stage.tscn")

const AuditScript: GDScript = preload("res://tools/stalkleheads_shot_audit.gd")
const PanelsScript: GDScript = preload("res://tools/stalkleheads_shot_panels.gd")
const PerformanceScript: GDScript = preload("res://tools/stalkleheads_shot_performance.gd")

var _stage: Stage
var _frames: int = 0

## The layout audit pass (tools/stalkleheads_shot_audit.gd), when the run was
## given `-- --audit <folder>`; the frames below are then not played.
var _audit: Node


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_stage = StageScene.instantiate()
	add_child(_stage)

	var settings: GameSettings = GameSettings.new()
	settings.mode = GameMode.Value.STALKLEHEADS
	settings.max_years = 10
	settings.player_count = 1
	settings.loans_enabled = true
	settings.rng_seed = 777
	var args: PackedStringArray = OS.get_cmdline_user_args()
	# `--seed N`: another match than the usual one, for a state seed 777 never
	# reaches (a company failing with no revenue left: seed 708, year 6).
	var seed_at: int = args.find("--seed")
	if seed_at >= 0 and seed_at + 1 < args.size():
		settings.rng_seed = int(args[seed_at + 1])
	# `--bots N`: that many bots in the match (decisions.md D462).
	var bots_at: int = args.find("--bots")
	if bots_at >= 0 and bots_at + 1 < args.size():
		settings.bot_count = int(args[bots_at + 1])
	var at: int = args.find("--audit")
	if at >= 0 and at + 1 < args.size():
		settings.margin_enabled = args.has("--margin")
	# The margin panels pass (tools/stalkleheads_shot_panels.gd).
	var panels_at: int = args.find("--panels")
	if panels_at >= 0 and panels_at + 1 < args.size():
		settings.margin_enabled = true
	if args.has("--performance") and args.has("long"):
		settings.starting_cash *= PerformanceScript.LONG_TIMES
	_stage.game().start_match(settings)
	# The PERFORMANCE tab (tools/stalkleheads_shot_performance.gd).
	var performance_at: int = args.find("--performance")
	if performance_at >= 0 and performance_at + 1 < args.size():
		_audit = PerformanceScript.new()
		_audit.set("stage", _stage)
		_audit.set("out_dir", args[performance_at + 1])
		var case_at: int = args.find("--case")
		if case_at >= 0 and case_at + 1 < args.size():
			_audit.set("case", args[case_at + 1])
		add_child(_audit)
		_audit.call("run")
	elif panels_at >= 0 and panels_at + 1 < args.size():
		_audit = PanelsScript.new()
		_audit.set("stage", _stage)
		_audit.set("out_dir", args[panels_at + 1])
		_audit.set("stress", args.has("--stress"))
		_audit.set("huge", args.has("--huge"))
		add_child(_audit)
		_audit.call("run")
	elif at >= 0 and at + 1 < args.size():
		_audit = AuditScript.new()
		_audit.set("stage", _stage)
		_audit.set("out_dir", args[at + 1])
		if args.has("--worst"):
			_audit.set("case", "worst")
		_audit.set("sorted", args.has("--sorted"))
		var owed_at: int = args.find("--owed")
		if owed_at >= 0 and owed_at + 1 < args.size():
			_audit.set("owed_percent", int(args[owed_at + 1]))
		_audit.set("forced", args.has("--forced"))
		var players_at: int = args.find("--players")
		if players_at >= 0 and players_at + 1 < args.size():
			_audit.set("extra_players", int(args[players_at + 1]) - 1)
		_audit.set("long_names", args.has("--long-names"))
		_audit.set("news_on", args.has("--news-on"))
		for option: String in ["--years", "--company"]:
			var option_at: int = args.find(option)
			if option_at >= 0 and option_at + 1 < args.size():
				_audit.set(option.substr(2).replace("-", "_"), args[option_at + 1])
		add_child(_audit)
		_audit.call("run")


func _process(_delta: float) -> void:
	if _audit != null:
		return
	_frames += 1
	var screen: GameplayScreen = _stage.game().current_screen() as GameplayScreen
	if screen == null:
		return
	if _frames == 3:
		var session: GameSession = _stage.game().session()
		for _year: int in 6:
			session.set_ready(session.local_player_id(), true)
		session.request_buy(session.local_player_id(), session.state().market.companies[0].id, 5)
		session.request_buy(session.local_player_id(), session.state().market.companies[7].id, 12)
		screen.news_panel().close()
	var tabs: MarketTabs = screen.market_tabs()
	if tabs == null:
		return
	if _shows_music():
		# The MUSIC tab in place of INDUSTRIES, with a made-up track list:
		# the soundtrack folder is not in every checkout.
		if _frames == 4:
			var catalog: SoundtrackCatalog = SoundtrackCatalog.new()
			catalog.folder = "res://tests/fixtures/"
			for number: int in 6:
				catalog.track_ids.append("Track %d" % (number + 1))
				catalog.lengths_msec.append(185000 + number * 7000)
			_stage.game().session().call("use_soundtrack", catalog)
		if _frames == 14:
			tabs.select_tab(MarketTabs.Tab.MUSIC)
		# `music-play` starts the first track, `music-pause` then pauses it, so
		# the list shows the current track's mark.
		if _frames == 14 and (_hover_arg().begins_with("music-p") or _hover_arg() == "music-sound"):
			_stage.game().session().request_music(GameSession.MusicRequest.PLAY)
		# `music-sound` also takes the mute off, so the speaker shows uncrossed
		# and shuffle is on: a match starts muted. Not saved anywhere.
		if _frames == 14 and _hover_arg() == "music-sound":
			Audio.set_music_muted(false)
			tabs.music_tab().shuffle_button().button_pressed = true
		if _frames == 15 and _hover_arg() == "music-pause":
			_stage.game().session().request_music(GameSession.MusicRequest.PAUSE)
	if _frames == 5 or _frames == 15:
		_hover(tabs)
	match _frames:
		8:
			tabs.select_tab(MarketTabs.Tab.MARKET)
			tabs.side_button(SidePanel.Page.HOLDINGS).pressed.emit()
		13:
			tabs.select_tab(MarketTabs.Tab.INDUSTRIES)
		18:
			tabs.show_company(_stage.game().session().state().market.companies[0].id)
			tabs.company_tab().pick_button().pressed.emit()
		23:
			screen.get_node("%EventFlavour").more_requested.emit()
		28:
			screen.news_panel().close()
			tabs.company_tab().pick_button().pressed.emit()
			tabs.company_tab().select_view(CompanyTab.View.PRICE)
		33:
			tabs.company_tab().select_view(CompanyTab.View.SALES)
		38:
			tabs.company_tab().select_view(CompanyTab.View.MARGIN)
		43:
			tabs.company_tab().select_view(CompanyTab.View.PER_SHARE)
		48:
			tabs.company_tab().select_view(CompanyTab.View.PE)
		53:
			tabs.select_tab(MarketTabs.Tab.MARKET)
		58:
			var right: ScrollContainer = tabs.market_tab().get_node("%RightScroll")
			right.scroll_vertical = 10000
		63:
			var state: GameState = _stage.game().session().state()
			for company: CompanyState in state.market.companies:
				if not MarketReadouts.desk_activity(state, company.id).is_empty():
					tabs.show_company(company.id)
					break
			tabs.company_tab().select_view(CompanyTab.View.TABLE)
		65:
			var body: ScrollContainer = tabs.company_tab().get_node("Scroll")
			body.scroll_vertical = 10000
		68:
			tabs.select_tab(MarketTabs.Tab.MARKET)
			tabs.side_button(SidePanel.Page.DESK).pressed.emit()
		70:
			tabs.side_panel().scroll_vertical = 10000
		73:
			tabs.side_button(SidePanel.Page.DESK).pressed.emit()
			var right: ScrollContainer = tabs.market_tab().get_node("%RightScroll")
			right.scroll_vertical = 0
		78:
			tabs.market_tab().show_history()
		83:
			tabs.select_tab(MarketTabs.Tab.EXCHANGE)
			var board: ScrollContainer = tabs.get_node("%ExchangeTab").get_node("%BoardScroll")
			board.scroll_vertical = 10000
		88:
			tabs.show_company(EarningsMarket.BOND_ID)
		93:
			tabs.show_company(_stage.game().session().state().market.companies[0].id)
			tabs.company_tab().select_view(CompanyTab.View.TABLE)
		95:
			var page: ScrollContainer = tabs.company_tab().get_node("Scroll")
			page.scroll_vertical = 130
		100:
			tabs.select_tab(MarketTabs.Tab.MARKET)
			tabs.side_button(SidePanel.Page.DESK).pressed.emit()
		102:
			# The DESK page from its CHATTER heading down (D442).
			var side: SidePanel = tabs.side_panel()
			var rule_top: float = (side.get_node("%ChatterRule") as Control).get_global_rect().position.y
			var page_top: float = (side.get_child(0) as Control).get_global_rect().position.y
			side.scroll_vertical = int(rule_top - page_top)


## `-- --hover company|industry|holding|event|industries|industries-stripe|music|music-none` puts the mouse on
## one row, to show a clickable row lit (D424): frame 6 for the Exchange (the
## second company's name, the second industry's line), frame 16 for Industries
## (its third line, or its fourth, a striped one). `music` shows the MUSIC tab
## at frame 16 with the mouse on its second track, `music-none` without.
## `music-play` and `music-pause` show it with the first track playing or
## paused and no mouse.
## `music-sound` shows it playing with the mute off and shuffle on.
func _hover(tabs: MarketTabs) -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var at: int = args.find("--hover")
	if at < 0 or at + 1 >= args.size():
		return
	var where: String = args[at + 1]
	var target: Control = null
	if where == "music" and _frames == 15:
		target = tabs.music_tab().rows()[1]
	elif where.begins_with("industries") and _frames == 15:
		var lines: Array[Control] = []
		for node: Node in tabs.industries_tab().find_children("*", "PanelContainer", true, false):
			if node is CellRow and (node as CellRow).mouse_filter == Control.MOUSE_FILTER_STOP:
				lines.append(node as Control)
		target = lines[3] if where.ends_with("stripe") else lines[2]
	if where.begins_with("music"):
		pass
	elif where == "event" and _frames == 5:
		target = _stage.game().current_screen().get_node("%EventPanel") as Control
	elif where == "holding" and _frames == 5:
		# The first line of YOUR STALKS, on its symbol.
		for node: Node in get_tree().root.find_children("*", "PanelContainer", true, false):
			if node is SideHoldingRow and (node as Control).is_visible_in_tree():
				target = node.get_node("%Name") as Control
				break
	elif not where.begins_with("industries") and _frames == 5:
		var wanted: CompanyRow.Kind = CompanyRow.Kind.COMPANY
		if where == "industry":
			wanted = CompanyRow.Kind.GROUP
		var seen: int = 0
		for node: Node in tabs.exchange().find_children("*", "PanelContainer", true, false):
			if not (node is CompanyRow) or node.get("_kind") != wanted:
				continue
			seen += 1
			if seen == 2:
				target = node as Control
				if where == "company":
					target = (node as CompanyRow).name_cell()
				break
	if target == null:
		return
	# Through the window, as tools/settings_shot.gd does: an event pushed
	# straight into the game's viewport does not set which control is hovered.
	var holder: Control = target.get_viewport().get_parent() as Control
	var scale_up: Vector2 = holder.size / Vector2(target.get_viewport().get_visible_rect().size)
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = holder.get_global_transform() * (target.get_global_rect().get_center().round() * scale_up)
	motion.global_position = motion.position
	Input.parse_input_event(motion)


## The word after `--hover`, or "" without one.
func _hover_arg() -> String:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var at: int = args.find("--hover")
	if at < 0 or at + 1 >= args.size():
		return ""
	return args[at + 1]


func _shows_music() -> bool:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var at: int = args.find("--hover")
	return at >= 0 and at + 1 < args.size() and args[at + 1].begins_with("music")
