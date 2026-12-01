class_name MusicMeter
extends Control
## The MUSIC tab's level meter (docs/music-player-plan.md §3.9, decisions.md
## D292): a row of bars that move with the music, in the middle column above
## the equalizer.
##
## Each frame it asks `Audio.music_levels` how loud each band is, hands that to
## a `MeterLevels` (which owns the rise, the fall and the peaks), and draws the
## result as columns of small blocks, the way a hardware meter looks. It
## shows what this machine can hear: stopped, paused or muted, the bars fall.
##
## Drawn with `_draw` rather than built from nodes: sixteen bars of a dozen
## blocks redrawn every frame are one function, not two hundred `ColorRect`s.


## Space between bars, in pixels.
const BAR_GAP: int = 1

## Height of one block and the gap above it.
const BLOCK: int = 2
const BLOCK_GAP: int = 1

## Where each color ends, as a share of the bar's height from the bottom
## (D295): green to 55%, yellow to 75%, orange to 90%, red above. The loudest
## moment in the soundtrack reaches 90% (`MeterLevels.CEILING_DB`), so red is
## rare and means it.
const GREEN_TO: float = 0.55
const YELLOW_TO: float = 0.75
const ORANGE_TO: float = 0.90


var _levels: MeterLevels = MeterLevels.new()
var _edges: PackedFloat32Array = MeterLevels.band_edges()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_levels.step(Audio.music_levels(_edges), delta)
	queue_redraw()


## The bars' state. For tests.
func levels() -> MeterLevels:
	return _levels


## The color of a lit block whose top is `height` (0 to 1) up the bar.
static func color_at(height: float) -> Color:
	if height <= GREEN_TO:
		return Palette.ACCENT
	if height <= YELLOW_TO:
		return Palette.CAUTION
	if height <= ORANGE_TO:
		return Palette.METER_HOT
	return Palette.DANGER


func _draw() -> void:
	var bars: int = MeterLevels.BANDS
	var bar_width: int = int((size.x - BAR_GAP * (bars - 1)) / bars)
	if bar_width < 1:
		return
	var pitch: int = BLOCK + BLOCK_GAP
	var blocks: int = int((size.y + BLOCK_GAP) / pitch)
	if blocks < 1:
		return
	var left: float = floorf((size.x - (bar_width * bars + BAR_GAP * (bars - 1))) / 2.0)
	for bar: int in bars:
		var x: float = left + bar * (bar_width + BAR_GAP)
		var lit: int = int(roundf(_levels.levels[bar] * blocks))
		# The peak mark sits on its block, or just above a bar that has reached it.
		var peak_block: int = -1
		var peak: int = int(roundf(_levels.peaks[bar] * blocks))
		if peak > 0:
			peak_block = maxi(peak - 1, lit)
		for block: int in blocks:
			var y: float = size.y - (block + 1) * pitch + BLOCK_GAP
			var color: Color = Palette.SURFACE_RAISED
			if block < lit:
				color = color_at(float(block + 1) / blocks)
			elif block == peak_block:
				color = Palette.TEXT
			draw_rect(Rect2(x, y, bar_width, BLOCK), color)
