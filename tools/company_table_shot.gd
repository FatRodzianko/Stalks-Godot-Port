extends Control
## Renders the Company tab's TABLE view (the earnings table) for one company at
## one year of a seeded solo match, so the table can be compared before and
## after a change (decisions.md D307).
##
## The match's length and the year to stop at come after `--` on the command
## line: `--max 20 --year 17` (the defaults) is year 17 of a twenty-year match,
## late enough that all five columns are filled. From the project root, in
## PowerShell:
##
##     $g = "<path to>\Godot_v4.7.2-stable_win64_console.exe"
##     $dir = "$env:TEMP\table_frames"
##     New-Item -ItemType Directory -Force $dir | Out-Null
##     & $g --path . res://tools/company_table_shot.tscn --write-movie "$dir\f.png" `
##          --quit-after 8 --fixed-fps 10 -- --max 20 --year 17
##
## Keep `f00000007.png`: by then the table has settled (a file shows the frame
## after its number, as in tools/dividers_shot.gd).
## A developer tool: `tools/` is not exported.

const StageScene: PackedScene = preload("res://src/ui/stage.tscn")

var _stage: Stage
var _frames: int = 0
var _max_years: int = 20
var _year: int = 17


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
	if _frames >= 5:
		# Scrolled so the table's row is at the top of the tab, whole.
		var scroll: ScrollContainer = tabs.company_tab().get_node("Scroll")
		var middle: Control = tabs.company_tab().get_node("Scroll/Body/Middle")
		scroll.scroll_vertical = int(middle.position.y) - 16
