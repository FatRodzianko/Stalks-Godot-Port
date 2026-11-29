extends Control
## Renders the Company tab's five charts (PRICE, SALES, MARGIN, PER SHARE, P/E)
## for one company at one year of a seeded solo match, so how wide each year is
## can be compared before and after a change (decisions.md D264).
##
## The match's length and the year to stop at come after `--` on the command
## line: `--max 10 --year 1` is year 1 of a ten-year match (the defaults). From
## the project root, in PowerShell:
##
##     $g = "<path to>\Godot_v4.7.2-stable_win64_console.exe"
##     $dir = "$env:TEMP\chart_frames"
##     New-Item -ItemType Directory -Force $dir | Out-Null
##     & $g --path . res://tools/company_chart_shot.tscn --write-movie "$dir\f.png" `
##          --quit-after 26 --fixed-fps 10 -- --max 10 --year 1
##
## `SHOTS` below names the file to keep for each chart (`f00000007.png` and so
## on: a file shows the frame after its number, as in tools/dividers_shot.gd).
## A developer tool: `tools/` is not exported.

const StageScene: PackedScene = preload("res://src/ui/stage.tscn")

## The file to keep for each chart, once it has settled.
const SHOTS: Dictionary[String, int] = {
	"price": 7,
	"sales": 11,
	"margin": 15,
	"per-share": 19,
	"pe": 23,
}

## Which chart to show at which frame.
const VIEWS: Dictionary[int, CompanyTab.View] = {
	5: CompanyTab.View.PRICE,
	9: CompanyTab.View.SALES,
	13: CompanyTab.View.MARGIN,
	17: CompanyTab.View.PER_SHARE,
	21: CompanyTab.View.PE,
}

var _stage: Stage
var _frames: int = 0
var _max_years: int = 10
var _year: int = 1


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var args: PackedStringArray = OS.get_cmdline_user_args()
	for index: int in args.size() - 1:
		if args[index] == "--max":
			_max_years = int(args[index + 1])
		elif args[index] == "--year":
			_year = int(args[index + 1])
	_stage = StageScene.instantiate()
	add_child(_stage)

	var settings: GameSettings = GameSettings.new()
	settings.mode = GameMode.Value.STALKLEHEADS
	settings.max_years = _max_years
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
		for _played: int in _year:
			session.set_ready(session.local_player_id(), true)
		screen.news_panel().close()
	var tabs: MarketTabs = screen.market_tabs()
	if tabs == null:
		return
	if _frames == 4:
		tabs.show_company(_stage.game().session().state().market.companies[0].id)
	if VIEWS.has(_frames):
		tabs.company_tab().select_view(VIEWS[_frames])
	if _frames >= 5:
		# Scrolled so the chart's row is at the top of the tab, whole.
		var scroll: ScrollContainer = tabs.company_tab().get_node("Scroll")
		var middle: Control = tabs.company_tab().get_node("Scroll/Body/Middle")
		scroll.scroll_vertical = int(middle.position.y) - 16
