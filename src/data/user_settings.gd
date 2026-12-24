class_name UserSettings
extends RefCounted
## Preferences this machine keeps between runs. Godot's equivalent of Unity's
## PlayerPrefs, written as a named file rather than hidden in the registry.
##
## **Only things a player sets once and expects to stay set.** Right now that
## is the effect volume, the music volume and equalizer, the display size and
## mode, whether the CRT effect is on, "Colorblind Mode", the "Jiggle Physics"
## gag and its strength, whether the year's news panel appears,
## and whether a BUY that borrows on margin asks first. The bar for adding
## anything else is high.
##
## **Match settings are not kept here, on purpose.** An earlier version
## remembered the Create Game fields — years, starting cash, loans, the game's
## name — so they came back next session. That was a convenience nobody asked
## for and it had a real cost: change the year limit once and the title screen
## stops showing the game's actual defaults, permanently, with nothing on
## screen to say why. The seed was excluded from that version for exactly this
## reason and the same reasoning applies to the rest of them. See
## docs/decisions.md D71.
##
## `user://` is the per-user writable directory and is never part of the
## exported game.


## Where the game keeps the file. Read through `file_path`, never directly.
const PATH: String = "user://settings.cfg"

const SECTION_AUDIO: String = "audio"

const SECTION_DISPLAY: String = "display"

## Half volume on a first run, at the owner's instruction on 2026-11-17.
##
## It was full until then. The game's loudest moments - a bankruptcy plays
## breaking glass and a scream together - are startling at 100 on a machine
## whose system volume is already up, and a player who has not met the game
## yet has no reason to expect them. Starting halfway means the first thing
## anybody does with the slider is turn it up, which is a better first move
## than turning it down.
const DEFAULT_VOLUME: int = 50

## The music's volume on a first run: half, like the effects. The owner's
## answer to Q3 of docs/music-player-plan.md (D288).
const DEFAULT_MUSIC_VOLUME: int = 50

## What a first run looks like: fullscreen, at whatever the monitor's own
## largest 16:9 size is. Written as a zero rather than a number because the
## answer depends on the monitor and this file does not know about monitors —
## `DisplayMode` resolves it. Every other game starts this way and a player
## who launches into a small window in the corner assumes something is wrong.
const USE_NATIVE: Vector2i = Vector2i.ZERO

const DEFAULT_FULLSCREEN: bool = true

## **Off until it is asked for.** The CRT effect is a taste, not an
## improvement: it warps the picture, softens the text and costs a little
## every frame. A player who has never heard of it should see the game the way
## it was drawn. See docs/decisions.md D94.
const DEFAULT_CRT_EFFECT: bool = false

## **Off until it is asked for.** "Colorblind Mode" shows the game's reds as
## magentas. Off, the game keeps the colors it was drawn in. See
## docs/decisions.md D456.
const DEFAULT_COLORBLIND_MODE: bool = false

## **Off until it is asked for.** "Jiggle Physics" is a gag: whatever is
## clicked or scrolled sways for a moment, and its neighbors with it. See
## docs/decisions.md D433 to D435.
const DEFAULT_JIGGLE_PHYSICS: bool = false

## How hard it wobbles, 0 to 100, when it is on.
const DEFAULT_JIGGLE_AMOUNT: int = 50

## Section for things about how the game is played rather than how it looks.
const SECTION_GAME: String = "game"

## **On until a player turns it off.** The year's news panel is the point of
## having one - a player who has never seen it should see it. Anyone who tires
## of it can tick "Don't show again" on the panel itself, and turn it back on
## from Settings. See docs/decisions.md D102.
const DEFAULT_SHOW_NEWS: bool = true

## **On until a player turns it off.** A StalkleHeads BUY that would borrow on
## margin asks first; the question has a "Don't show again" box, and Settings
## turns it back on. Kept between matches; the Buy on margin switch itself is
## not, and starts off in every match. See decisions.md D268.
const DEFAULT_CONFIRM_MARGIN_BUYS: bool = true

## **On until a player turns it off.** After a year in which a margin call was
## not covered and stalks were sold for the player, a panel lists what was sold.
## It has a "Don't show again" box, and the MARGIN dialog's "Show what a
## margin call sold" turns it back on. See decisions.md D312.
const DEFAULT_SHOW_MARGIN_SALES: bool = true


var volume_percent: int = DEFAULT_VOLUME

## The music's volume, 0 to 100. Mute is not kept: every match starts muted.
var music_volume_percent: int = DEFAULT_MUSIC_VOLUME

## Whether the MUSIC tab's equalizer is on, and its ten gains in whole
## decibels (`EqualizerCurve`, D293). Off and flat on a first run. Kept as a
## list of numbers so the file stays readable by hand.
var music_eq_on: bool = false
var music_eq_gains: Array[int] = EqualizerCurve.flat()

## The MUSIC tab's LO-FI bitcrusher (`LoFiRules`, D296, D297): on or off, and its
## bits and rate in kHz. Off, 16 bits and 44 kHz on a first run.
var music_lofi_on: bool = false
var music_lofi_bits: int = LoFiRules.CLEAN_BITS
var music_lofi_rate_khz: int = LoFiRules.CLEAN_RATE_KHZ

## The size of the image the game renders, or `USE_NATIVE`. See
## `DisplaySettings` for what that means.
var resolution: Vector2i = USE_NATIVE

var fullscreen: bool = DEFAULT_FULLSCREEN

## Whether to draw the game through the CRT shader.
var crt_effect: bool = DEFAULT_CRT_EFFECT

## Whether the game's reds are shown as magentas.
var colorblind_mode: bool = DEFAULT_COLORBLIND_MODE

## Whether the picture wobbles after a click or a scroll, and how hard.
var jiggle_physics: bool = DEFAULT_JIGGLE_PHYSICS
var jiggle_amount: int = DEFAULT_JIGGLE_AMOUNT

## Whether the year's news comes up in a panel when the year turns.
var show_news: bool = DEFAULT_SHOW_NEWS

## Whether a BUY that borrows on margin asks first.
var confirm_margin_buys: bool = DEFAULT_CONFIRM_MARGIN_BUYS

## Whether the year a margin call sold stalks for the player says what it sold.
var show_margin_sales: bool = DEFAULT_SHOW_MARGIN_SALES

## The file `load_from` and `save_to` use when they are not handed one. `PATH`
## in the game. **The test run points it somewhere else** before any test starts
## (`tests/fixtures/test_run_setup.gd`), because the game and its tests share one
## `user://` folder: before that, running the suite on the machine the game is
## played on rewrote the player's volume, resolution and the rest. See
## docs/decisions.md D316.
static var file_path: String = PATH


## Reads the file, or returns the defaults above if there is not one.
##
## A missing or corrupt file is not a failure: it is what the first run looks
## like. Godot's `ConfigFile.load` reports both the same way and both deserve
## the same answer, so neither is logged.
static func load_from(path: String = "") -> UserSettings:
	var settings: UserSettings = UserSettings.new()
	var file: ConfigFile = ConfigFile.new()
	if file.load(_chosen(path)) != OK:
		return settings

	settings.volume_percent = clampi(
		ConfigValues.read_int(file, SECTION_AUDIO, "volume_percent", DEFAULT_VOLUME), 0, 100
	)
	settings.music_volume_percent = clampi(
		ConfigValues.read_int(file, SECTION_AUDIO, "music_volume_percent", DEFAULT_MUSIC_VOLUME), 0, 100
	)
	settings.music_eq_on = ConfigValues.read_bool(file, SECTION_AUDIO, "music_eq_on", false)
	var gains: Variant = file.get_value(SECTION_AUDIO, "music_eq_gains", [])
	if gains is Array:
		settings.music_eq_gains = EqualizerCurve.clean(gains)
	settings.music_lofi_on = ConfigValues.read_bool(file, SECTION_AUDIO, "music_lofi_on", false)
	settings.music_lofi_bits = LoFiRules.clean(
		LoFiRules.BITS, file.get_value(SECTION_AUDIO, "music_lofi_bits", LoFiRules.CLEAN_BITS)
	)
	settings.music_lofi_rate_khz = LoFiRules.clean(
		LoFiRules.RATES_KHZ, file.get_value(SECTION_AUDIO, "music_lofi_rate_khz", LoFiRules.CLEAN_RATE_KHZ)
	)
	settings.fullscreen = ConfigValues.read_bool(
		file, SECTION_DISPLAY, "fullscreen", DEFAULT_FULLSCREEN
	)
	settings.crt_effect = ConfigValues.read_bool(
		file, SECTION_DISPLAY, "crt_effect", DEFAULT_CRT_EFFECT
	)
	settings.colorblind_mode = ConfigValues.read_bool(
		file, SECTION_DISPLAY, "colorblind_mode", DEFAULT_COLORBLIND_MODE
	)
	settings.jiggle_physics = ConfigValues.read_bool(
		file, SECTION_DISPLAY, "jiggle_physics", DEFAULT_JIGGLE_PHYSICS
	)
	settings.jiggle_amount = clampi(
		ConfigValues.read_int(file, SECTION_DISPLAY, "jiggle_amount", DEFAULT_JIGGLE_AMOUNT), 0, 100
	)
	settings.show_news = ConfigValues.read_bool(file, SECTION_GAME, "show_news", DEFAULT_SHOW_NEWS)
	settings.confirm_margin_buys = ConfigValues.read_bool(
		file, SECTION_GAME, "confirm_margin_buys", DEFAULT_CONFIRM_MARGIN_BUYS
	)
	settings.show_margin_sales = ConfigValues.read_bool(
		file, SECTION_GAME, "show_margin_sales", DEFAULT_SHOW_MARGIN_SALES
	)
	# Stored as two integers rather than a Vector2i so the file stays something
	# a person can read and correct by hand after a bad resolution has locked
	# them out of the settings screen.
	var width: int = ConfigValues.read_int(file, SECTION_DISPLAY, "resolution_width", 0)
	var height: int = ConfigValues.read_int(file, SECTION_DISPLAY, "resolution_height", 0)
	settings.resolution = Vector2i(maxi(width, 0), maxi(height, 0))
	return settings


## Writes the file. Silent on failure, because a player whose disk is full has
## larger problems than a forgotten volume and nothing here is worth
## interrupting a game for.
func save_to(path: String = "") -> void:
	var file: ConfigFile = ConfigFile.new()
	file.set_value(SECTION_AUDIO, "volume_percent", volume_percent)
	file.set_value(SECTION_AUDIO, "music_volume_percent", music_volume_percent)
	file.set_value(SECTION_AUDIO, "music_eq_on", music_eq_on)
	file.set_value(SECTION_AUDIO, "music_eq_gains", music_eq_gains)
	file.set_value(SECTION_AUDIO, "music_lofi_on", music_lofi_on)
	file.set_value(SECTION_AUDIO, "music_lofi_bits", music_lofi_bits)
	file.set_value(SECTION_AUDIO, "music_lofi_rate_khz", music_lofi_rate_khz)
	file.set_value(SECTION_DISPLAY, "fullscreen", fullscreen)
	file.set_value(SECTION_DISPLAY, "crt_effect", crt_effect)
	file.set_value(SECTION_DISPLAY, "colorblind_mode", colorblind_mode)
	file.set_value(SECTION_DISPLAY, "jiggle_physics", jiggle_physics)
	file.set_value(SECTION_DISPLAY, "jiggle_amount", jiggle_amount)
	file.set_value(SECTION_GAME, "show_news", show_news)
	file.set_value(SECTION_GAME, "confirm_margin_buys", confirm_margin_buys)
	file.set_value(SECTION_GAME, "show_margin_sales", show_margin_sales)
	file.set_value(SECTION_DISPLAY, "resolution_width", resolution.x)
	file.set_value(SECTION_DISPLAY, "resolution_height", resolution.y)
	file.save(_chosen(path))


## The path a caller named, or `file_path` when it named none.
static func _chosen(path: String) -> String:
	if path.is_empty():
		return file_path
	return path
