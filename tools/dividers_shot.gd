extends Control
## Renders the StalkleHeads views the section dividers touch (decisions.md
## D254), so they can be compared before and after: the side panel's DESK page
## on EXCHANGE, top and scrolled to its CHATTER; MARKET; INDUSTRIES, top and
## with its news scrolled to the bottom; COMPANY, top and scrolled to its
## INVESTORS and NPC ACTIVITY, on the company the most desk traders traded. A
## seeded solo match, six years in, the same one tools/stalkleheads_shot.gd
## uses.
##
## Runs the real game with Movie Maker, as tools/loan_shot.gd explains. From
## the project root, in PowerShell:
##
##     $g = "<path to>\Godot_v4.7.2-stable_win64_console.exe"
##     $dir = "$env:TEMP\divider_frames"
##     New-Item -ItemType Directory -Force $dir | Out-Null
##     & $g --path . res://tools/dividers_shot.tscn --write-movie "$dir\f.png" `
##          --quit-after 40 --fixed-fps 10
##
## Each view is held for four frames; `SHOTS` below names the file to keep
## for each (`f00000007.png` and so on: a file shows the frame after its
## number, so each is the last before the next view). Scrolling is done on
## every `ScrollContainer` in the view, so the same script works whichever part
## of a tab scrolls. A developer tool:
## `tools/` is not exported.

const StageScene: PackedScene = preload("res://src/ui/stage.tscn")

## The file to keep for each view, once it has settled.
const SHOTS: Dictionary[String, int] = {
	"exchange": 7,
	"exchange-chatter": 11,
	"market": 15,
	"industries": 19,
	"industries-scrolled": 23,
	"company": 27,
	"company-scrolled": 31,
}

var _stage: Stage
var _frames: int = 0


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
	_stage.game().start_match(settings)


func _process(_delta: float) -> void:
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
	match _frames:
		5:
			tabs.select_tab(MarketTabs.Tab.EXCHANGE)
			tabs.side_button(SidePanel.Page.DESK).pressed.emit()
		9:
			_scroll_to_bottom(tabs.side_panel())
		13:
			tabs.select_tab(MarketTabs.Tab.MARKET)
		17:
			tabs.select_tab(MarketTabs.Tab.INDUSTRIES)
		21:
			_scroll_to_bottom(tabs.industries_tab())
		25:
			# The company the most desk traders traded, so its NPC table has
			# several rows.
			var state: GameState = _stage.game().session().state()
			var busiest: StringName = state.market.companies[0].id
			var most: int = 0
			for company: CompanyState in state.market.companies:
				var traded: int = MarketReadouts.desk_activity(state, company.id).size()
				if traded > most:
					most = traded
					busiest = company.id
			tabs.show_company(busiest)
			tabs.company_tab().select_view(CompanyTab.View.TABLE)
		29:
			_scroll_to_bottom(tabs.company_tab())


## Scrolls `view`, and every scroll inside it, as far down as it goes.
static func _scroll_to_bottom(view: Control) -> void:
	var scrolls: Array[Node] = view.find_children("*", "ScrollContainer", true, false)
	if view is ScrollContainer:
		scrolls.append(view)
	for scroll: Node in scrolls:
		(scroll as ScrollContainer).scroll_vertical = 100000
