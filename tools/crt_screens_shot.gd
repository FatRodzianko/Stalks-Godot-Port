extends Control
## Renders three screens with the CRT effect, at the window's real size, so a
## change to the shader can be compared before and after by pixels rather than
## by eye (decisions.md D94 says why the eye is not enough).
##
## The three pictures are the title screen, the StalkleHeads Exchange and the
## Company tab's P/E chart, in a seeded solo match four years in, saved as
## `title.png`, `exchange.png` and `company-pe.png`. From the project root, in
## PowerShell:
##
##     $g = "<path to>\Godot_v4.7.2-stable_win64_console.exe"
##     & $g --path . res://tools/crt_screens_shot.tscn --fixed-fps 10 `
##          -- --size 1920x1080 --out "$env:TEMP\crt_after"
##
## Options after `--`:
##
##   * `--size WxH` - the window. 1280x720, 1920x1080 and 2560x1440 are two,
##     three and four times the game's picture, and the effect lines up
##     differently on each.
##   * `--fullscreen` instead of `--size`, for a size the desktop cannot hold
##     as a window (2560x1440 on a 1440p monitor). The picture comes out at the
##     monitor's own size.
##   * `--crt off` - the same screens with no effect, the baseline the
##     comparison tool measures against.
##   * `--set name=value` - overrides one of the shader's numbers for this run
##     only, so settings can be tried without editing the shader. Repeatable.
##
## **Not Movie Maker, which the other `*_shot` tools use.** Movie Maker writes
## frames at the project's base window size, 1280x720, whatever the window is
## actually showing, and an effect drawn in monitor pixels looks different at
## the wrong size. This saves what the window itself shows.
##
## `--fixed-fps` makes the scanline noise, which runs on time, identical in
## every run. Then `tools/crt_compare.gd` on a pair of pictures gives the
## numbers.
##
## This is a developer tool, not part of the game: `tools/` is excluded from
## the export (see `export_presets.cfg`) so none of it ships.

const StageScene: PackedScene = preload("res://src/ui/stage.tscn")

## Which picture to save at which frame, each a couple of frames after the
## screen was put up so it has settled.
const SHOTS: Dictionary[int, String] = {
	8: "title.png",
	20: "exchange.png",
	30: "company-pe.png",
}

var _stage: Stage
var _frames: int = 0
var _crt: bool = true
var _size: Vector2i = Vector2i(1920, 1080)
var _fullscreen: bool = false
var _out: String = ""
var _overrides: Dictionary[String, float] = {}


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_read_arguments()
	_stage = StageScene.instantiate()
	add_child(_stage)
	DisplayMode.apply(get_window(), _size, _fullscreen)


func _process(_delta: float) -> void:
	_frames += 1
	if SHOTS.has(_frames):
		_save(SHOTS[_frames])
	if _frames > 30:
		get_tree().quit()
		return
	match _frames:
		3:
			_set_up_the_title_screen()
		10:
			_start_a_match()
		12:
			var session: GameSession = _stage.game().session()
			for _year: int in 4:
				session.set_ready(session.local_player_id(), true)
			_screen().news_panel().close()
			_screen().market_tabs().select_tab(MarketTabs.Tab.EXCHANGE)
		22:
			var tabs: MarketTabs = _screen().market_tabs()
			tabs.show_company(_stage.game().session().state().market.companies[0].id)
			tabs.company_tab().select_view(CompanyTab.View.PE)


func _read_arguments() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	_fullscreen = args.has("--fullscreen")
	for index: int in args.size() - 1:
		var value: String = args[index + 1]
		match args[index]:
			"--crt":
				_crt = value == "on"
			"--size":
				var parts: PackedStringArray = value.split("x")
				_size = Vector2i(int(parts[0]), int(parts[1]))
			"--out":
				_out = value
			"--set":
				var pair: PackedStringArray = value.split("=")
				_overrides[pair[0]] = float(pair[1])


func _set_up_the_title_screen() -> void:
	var splash: SplashScreen = _stage.game().current_screen() as SplashScreen
	if splash != null:
		splash.skip()
	# The development panel sits over the title screen's top-left in a debug
	# run; it is not what a player sees. F1 hides it by hand.
	for panel: Node in _stage.find_children("*", "DevOverlay", true, false):
		(panel as CanvasItem).visible = false
	_stage.crt_overlay().enable(_crt)
	for parameter: String in _overrides:
		CrtOverlay.MATERIAL.set_shader_parameter(parameter, _overrides[parameter])


## What the window is showing right now, at the window's own size.
func _save(file_name: String) -> void:
	if _out.is_empty():
		return
	DirAccess.make_dir_recursive_absolute(_out)
	var picture: Image = get_viewport().get_texture().get_image()
	picture.save_png(_out.path_join(file_name))
	print("wrote %s at %s" % [file_name, picture.get_size()])


func _screen() -> GameplayScreen:
	return _stage.game().current_screen() as GameplayScreen


## A fixed seed, so every run shows the same market.
func _start_a_match() -> void:
	var settings: GameSettings = GameSettings.new()
	settings.mode = GameMode.Value.STALKLEHEADS
	settings.max_years = 10
	settings.player_count = 1
	settings.loans_enabled = true
	settings.rng_seed = 777
	_stage.game().start_match(settings)
