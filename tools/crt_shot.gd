extends Control
## Renders a picture of the title screen with the CRT effect switched on, so
## the effect can be looked at without starting the game and walking to
## Settings.
##
## **Why this exists.** The shader is the one part of this project that no test
## can reach: the suite runs headless, nothing is rendered, and the shader is
## never compiled. A shader that fails to compile passes every test in the
## repository. This renders it for real and writes a PNG.
##
## It forces a window on the way in, whatever the saved settings say, so
## running this does not throw the machine into fullscreen for a second.
##
## From the project root, in PowerShell:
##
##     $g = "<path to>\Godot_v4.7.2-stable_win64_console.exe"
##     $dir = "$env:TEMP\stalks_frames"
##     New-Item -ItemType Directory -Force $dir | Out-Null
##     & $g --path . res://tools/crt_shot.tscn --write-movie "$dir\crt.png" `
##          --quit-after 12 --fixed-fps 10
##
## The frames land as `crt00000001.png` onwards; the last one is the one to
## look at. Watch the console output as well: a shader that will not compile
## says so there and nowhere else.
##
## Set `EFFECT_ON` to false to render the same screen without the effect, which
## is what the comparison is against.
##
## Set `SHOW_THE_BOARD` to render the playing screen instead of the title
## screen. The board is the better subject for anything about text: it is a
## table of evenly spaced rows, so a fault that varies down the screen shows up
## as some rows looking different from their neighbors.
##
## Arguments after `--`, for "Jiggle Physics" (D433):
##
##   --jiggle    starts a full-strength wobble at frame 10, so the last frame
##               shows it a tenth of a second in
##   --crt-off   the CRT effect off, whatever `EFFECT_ON` says, to see the
##               wobble on its own material
##   --board     a match rather than the title screen, as `SHOW_THE_BOARD`
##   --stalkleheads  the same, a StalkleHeads match
##   --click-at=X,Y   a real left click at that point of the 640x360 picture:
##               the pointer moves there at frame 8 and presses at frame 10,
##               so whatever is under it squiggles, and what is near it
##               too (D434, D435)
##   --scroll-at=X,Y  the same with the mouse wheel, which squiggles the list
##               being scrolled
##
## This is a developer tool, not part of the game: `tools/` is excluded from
## the export (see `export_presets.cfg`) so none of it ships.

const StageScene: PackedScene = preload("res://src/ui/stage.tscn")

## Whether to draw the effect. The point of the tool, but useful both ways.
const EFFECT_ON: bool = true

## A window rather than the whole screen, and a size the picture fits exactly:
## 1920x1080 is three times 640x360, so nothing is letterboxed and the shader
## sees the same enlargement most players will.
const WINDOW: Vector2i = Vector2i(1920, 1080)

## Whether to start a match rather than stay on the title screen.
const SHOW_THE_BOARD: bool = false

## Whether to get rid of the studio logo. Set false to photograph the logo
## itself, which is the one place in the game with a large pixel-art image
## rather than text, and so the one place a sampling fault shows up as a
## jagged edge rather than as a soft letter. Give it thirty frames or so, or
## the capture lands during the fade.
const SKIP_THE_SPLASH: bool = true

var _stage: Stage

## Movie Maker starts drawing immediately, so the screen needs a frame or two
## to exist before anything can be switched on.
var _frames: int = 0


## The splash runs in front of the title screen in any run with a real window,
## and this has one. Four and a half seconds of logo at ten frames a second is
## forty-five frames of the wrong picture.
func _skip_the_splash() -> void:
	if not SKIP_THE_SPLASH:
		return
	var splash: SplashScreen = _stage.game().current_screen() as SplashScreen
	if splash != null:
		splash.skip()


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_stage = StageScene.instantiate()
	add_child(_stage)
	# `Main._ready` has already applied the saved display settings by now, so
	# this undoes that rather than pre-empting it.
	DisplayMode.apply(get_window(), WINDOW, false)


func _process(_delta: float) -> void:
	_frames += 1
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if _frames == 10 and args.has("--jiggle"):
		_stage.crt_overlay().enable_jiggle(true, 100)
		_stage.crt_overlay().kick_jiggle()
	_play_the_pointer(args)
	if _frames != 3:
		return
	_skip_the_splash()
	if SHOW_THE_BOARD or args.has("--board") or args.has("--stalkleheads"):
		_start_a_match()
	_stage.crt_overlay().enable(EFFECT_ON and not args.has("--crt-off"))


## A fixed seed, so the board says the same thing in both renders. Comparing
## two pictures of different markets would measure the market.
func _start_a_match() -> void:
	var settings: GameSettings = GameSettings.new()
	settings.max_years = 10
	settings.player_count = 1
	settings.loans_enabled = true
	settings.rng_seed = 555
	if OS.get_cmdline_user_args().has("--stalkleheads"):
		settings.mode = GameMode.Value.STALKLEHEADS
	_stage.game().start_match(settings)


## `--click-at` and `--scroll-at`: a real pointer, through the window as a
## mouse goes, so the game decides what is under it exactly as in play.
func _play_the_pointer(args: PackedStringArray) -> void:
	var at: Vector2 = Vector2(-1, -1)
	var wheel: bool = false
	for arg: String in args:
		if arg.begins_with("--click-at=") or arg.begins_with("--scroll-at="):
			var xy: PackedStringArray = arg.get_slice("=", 1).split(",")
			at = Vector2(float(xy[0]), float(xy[1]))
			wheel = arg.begins_with("--scroll-at=")
	if at.x < 0.0:
		return
	if _frames == 3:
		_stage.crt_overlay().enable_jiggle(true, UserSettings.DEFAULT_JIGGLE_AMOUNT)
	var screen: Control = _stage.screen_control()
	var in_window: Vector2 = screen.position + (at + Vector2(0.5, 0.5)) * float(_stage.picture_scale())
	if _frames == 8:
		var motion: InputEventMouseMotion = InputEventMouseMotion.new()
		motion.position = in_window
		motion.global_position = in_window
		Input.parse_input_event(motion)
	if _frames == 10:
		var press: InputEventMouseButton = InputEventMouseButton.new()
		press.button_index = MOUSE_BUTTON_LEFT
		if wheel:
			press.button_index = MOUSE_BUTTON_WHEEL_DOWN
		press.pressed = true
		press.position = in_window
		press.global_position = in_window
		Input.parse_input_event(press)
