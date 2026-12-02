class_name MusicIcon
extends RefCounted
## The music player's symbols - play, pause, stop, next, back, shuffle, the
## speaker, and LO-FI's step arrows - as small
## textures a `Button` or a `TextureRect` can carry, drawn here pixel by pixel
## like `StatusDot` rather than shipped as images (docs/music-player-plan.md
## §3.3, decisions.md D291).
##
## 7 pixels high, a whole number of the game's pixels, so they stay sharp at
## every enlargement; 7 wide, or 9 for shuffle and the speaker, which need the
## room (D295). Made once per shape and color, and shared.
##
## **Colored by the button, mostly.** The transport, shuffle and step buttons
## draw theirs in white, and the theme's `icon_*_color` tints them by state:
## dark on the bright hover, green when pressed, faint when disabled, and
## gray-or-green for shuffle (`MusicButton`, `ShuffleButton` in the theme).
## MUTED alone carries two colors - a gray speaker, a red cross - via `mark`.


## New shapes go at the end: a track row stores its marker as the number.
enum Shape { PLAY, PAUSE, STOP, NEXT, BACK, SHUFFLE, SPEAKER, MUTED, STEP_DOWN }

const SIZE: int = 7

## The wide shapes' width.
const WIDE: int = 9

static var _made: Dictionary[String, ImageTexture] = {}


## `shape` in `color`; the pixels `is_mark` names, if any, in `mark`.
static func texture(shape: Shape, color: Color, mark: Color = color) -> ImageTexture:
	var key: String = "%d/%s/%s" % [shape, color.to_html(), mark.to_html()]
	if not _made.has(key):
		var image: Image = Image.create_empty(width_of(shape), SIZE, false, Image.FORMAT_RGBA8)
		image.fill(Color(0, 0, 0, 0))
		for y: int in SIZE:
			for x: int in width_of(shape):
				if is_mark(shape, x, y):
					image.set_pixel(x, y, mark)
				elif is_lit(shape, x, y):
					image.set_pixel(x, y, color)
		_made[key] = ImageTexture.create_from_image(image)
	return _made[key]


static func width_of(shape: Shape) -> int:
	match shape:
		Shape.SHUFFLE, Shape.SPEAKER, Shape.MUTED:
			return WIDE
	return SIZE


## Whether pixel (x, y) is the second color: MUTED's cross.
static func is_mark(shape: Shape, x: int, y: int) -> bool:
	if shape != Shape.MUTED or x < 5 or y < 2 or y > 5:
		return false
	var across: int = x - 5
	var down: int = y - 2
	return across == down or across == 3 - down


## Whether pixel (x, y) of `shape` is drawn. Public so a test can read the
## shapes without decoding a texture.
static func is_lit(shape: Shape, x: int, y: int) -> bool:
	# Half a triangle's height from the middle row: 3 at the middle, 0 at the
	# top and bottom rows, so a triangle is 4 pixels wide at its widest.
	var reach: int = 3 - absi(y - 3)
	match shape:
		Shape.PLAY:
			# Columns 2 to 5, one right of the box's middle: a triangle's
			# weight sits at its flat back, so centered by its box it looks
			# pushed left (the owner, on the first build).
			return x >= 2 and x <= 2 + reach
		Shape.PAUSE:
			return x == 1 or x == 2 or x == 4 or x == 5
		Shape.STOP:
			return x >= 1 and x <= 5 and y >= 1 and y <= 5
		Shape.NEXT:
			return (x >= 0 and x <= reach) or x == 5 or x == 6
		Shape.BACK:
			return x == 0 or x == 1 or (x >= 6 - reach and x <= 6)
		Shape.STEP_DOWN:
			return x <= 5 and x >= 5 - reach
		Shape.SHUFFLE:
			return _shuffle_lit(x, y)
		Shape.SPEAKER:
			return _speaker_lit(x, y) or (x == 6 and y >= 2 and y <= 4) or (x == 8 and y >= 1 and y <= 5)
		Shape.MUTED:
			return _speaker_lit(x, y)
	return false


## Two arrows crossing, left to right: one from top-left to bottom-right, one
## from bottom-left to top-right, each with a head at the right edge.
static func _shuffle_lit(x: int, y: int) -> bool:
	const PIXELS: Array[Vector2i] = [
		Vector2i(7, 0),
		Vector2i(0, 1), Vector2i(1, 1), Vector2i(5, 1), Vector2i(6, 1), Vector2i(7, 1), Vector2i(8, 1),
		Vector2i(2, 2), Vector2i(4, 2), Vector2i(7, 2),
		Vector2i(3, 3),
		Vector2i(2, 4), Vector2i(4, 4), Vector2i(7, 4),
		Vector2i(0, 5), Vector2i(1, 5), Vector2i(5, 5), Vector2i(6, 5), Vector2i(7, 5), Vector2i(8, 5),
		Vector2i(7, 6),
	]
	return PIXELS.has(Vector2i(x, y))


## A speaker's box and cone, the left four columns.
static func _speaker_lit(x: int, y: int) -> bool:
	if x <= 1:
		return y >= 2 and y <= 4
	if x == 2:
		return y >= 1 and y <= 5
	return x == 3
