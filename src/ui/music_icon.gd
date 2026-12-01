class_name MusicIcon
extends RefCounted
## The music player's symbols - play, pause, stop, next, back - as small
## textures a `Button` or a `TextureRect` can carry, drawn here pixel by pixel
## like `StatusDot` rather than shipped as images (docs/music-player-plan.md
## §3.3, decisions.md D291).
##
## 7 x 7 pixels, a whole number of the game's pixels, so they stay sharp at
## every enlargement. Made once per shape and color, and shared.


enum Shape { PLAY, PAUSE, STOP, NEXT, BACK }

const SIZE: int = 7

static var _made: Dictionary[String, ImageTexture] = {}


static func texture(shape: Shape, color: Color) -> ImageTexture:
	var key: String = "%d/%s" % [shape, color.to_html()]
	if not _made.has(key):
		var image: Image = Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
		image.fill(Color(0, 0, 0, 0))
		for y: int in SIZE:
			for x: int in SIZE:
				if is_lit(shape, x, y):
					image.set_pixel(x, y, color)
		_made[key] = ImageTexture.create_from_image(image)
	return _made[key]


## Whether pixel (x, y) of `shape` is drawn. Public so a test can read the
## shapes without decoding a texture.
static func is_lit(shape: Shape, x: int, y: int) -> bool:
	# Half a triangle's height from the middle row: 3 at the middle, 0 at the
	# top and bottom rows, so a triangle is 4 pixels wide at its widest.
	var reach: int = 3 - absi(y - 3)
	match shape:
		Shape.PLAY:
			return x >= 1 and x <= 1 + reach
		Shape.PAUSE:
			return x == 1 or x == 2 or x == 4 or x == 5
		Shape.STOP:
			return x >= 1 and x <= 5 and y >= 1 and y <= 5
		Shape.NEXT:
			return (x >= 0 and x <= reach) or x == 5 or x == 6
		Shape.BACK:
			return x == 0 or x == 1 or (x >= 6 - reach and x <= 6)
	return false
