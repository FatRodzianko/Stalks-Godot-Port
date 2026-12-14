class_name MusicIcon
extends RefCounted
## The music player's symbols - play, pause, stop, next, back, shuffle, the
## speaker, and LO-FI's step arrows - as small textures a `Button` or a
## `TextureRect` can carry (docs/music-player-plan.md §3.3).
##
## **They are sprites** (decisions.md D431), in
## `assets/sprites/ui/music-player/`, used as drawn: one sprite pixel is one of
## the game's pixels. Until D431 this file drew each one pixel by pixel in
## code (D291).
##
## 7 pixels high; 7 wide, or 9 for shuffle and the speaker, which need the
## room (D295). **A replacement sprite keeps its canvas size.** A button
## centers its symbol, and these sizes land on whole pixels in the buttons as
## they are; another size may land half a pixel off, where slanted edges come
## out dim and uneven (D430).
##
## **White sprites, colored here or by the button.** Every sprite but MUTED is
## white. `texture` gives a copy in one color, made once per shape and color
## and shared. The transport, shuffle and step buttons ask for white, and the
## theme's `icon_*_color` tints it by state: dark on the bright hover, green
## when pressed, faint when disabled, and gray-or-green for shuffle
## (`MusicButton`, `ShuffleButton` in the theme).
##
## **MUTED is drawn in its own two colors** - a gray speaker, a red cross -
## and `as_drawn` gives it unchanged. The theme's `MuteButton` does not tint
## it while the button is pressed, which is while the music is muted.
##
## **LO-FI's left arrow has no sprite:** it is PLAY, turned to point left
## (the owner, D431). The right arrow is PLAY itself.


## New shapes go at the end: a track row stores its marker as the number.
enum Shape { PLAY, PAUSE, STOP, NEXT, BACK, SHUFFLE, SPEAKER, MUTED, STEP_DOWN }

const SIZE: int = 7

## The wide shapes' width.
const WIDE: int = 9

## STEP_DOWN is PLAY's sprite mirrored, and so is not listed.
const SPRITES: Dictionary[Shape, Texture2D] = {
	Shape.PLAY: preload("res://assets/sprites/ui/music-player/play.png"),
	Shape.PAUSE: preload("res://assets/sprites/ui/music-player/pause.png"),
	Shape.STOP: preload("res://assets/sprites/ui/music-player/stop.png"),
	Shape.NEXT: preload("res://assets/sprites/ui/music-player/next.png"),
	Shape.BACK: preload("res://assets/sprites/ui/music-player/back.png"),
	Shape.SHUFFLE: preload("res://assets/sprites/ui/music-player/shuffle.png"),
	Shape.SPEAKER: preload("res://assets/sprites/ui/music-player/speaker.png"),
	Shape.MUTED: preload("res://assets/sprites/ui/music-player/speaker-muted.png"),
}

static var _made: Dictionary[String, ImageTexture] = {}
static var _images: Dictionary[Shape, Image] = {}


## `shape` with every drawn pixel in `color`.
static func texture(shape: Shape, color: Color) -> ImageTexture:
	var key: String = "%d/%s" % [shape, color.to_html()]
	if not _made.has(key):
		_made[key] = tinted(image_of(shape), color)
	return _made[key]


## `shape` in the colors its sprite is drawn in. For MUTED.
static func as_drawn(shape: Shape) -> ImageTexture:
	var key: String = "%d/drawn" % shape
	if not _made.has(key):
		_made[key] = ImageTexture.create_from_image(image_of(shape))
	return _made[key]


## A copy of `image` with every drawn pixel in `color`. The image itself is
## not changed.
static func tinted(image: Image, color: Color) -> ImageTexture:
	var copy: Image = Image.create_empty(image.get_width(), image.get_height(), false, Image.FORMAT_RGBA8)
	copy.fill(Color(0, 0, 0, 0))
	for y: int in image.get_height():
		for x: int in image.get_width():
			if image.get_pixel(x, y).a > 0.0:
				copy.set_pixel(x, y, color)
	return ImageTexture.create_from_image(copy)


## The sprite's pixels, read once. STEP_DOWN's are PLAY's, mirrored.
static func image_of(shape: Shape) -> Image:
	if not _images.has(shape):
		if shape == Shape.STEP_DOWN:
			_images[shape] = _step_down()
		else:
			_images[shape] = SPRITES[shape].get_image()
	return _images[shape]


static func width_of(shape: Shape) -> int:
	return image_of(shape).get_width()


## Whether pixel (x, y) of `shape` is drawn. For tests.
static func is_lit(shape: Shape, x: int, y: int) -> bool:
	var image: Image = image_of(shape)
	if x < 0 or y < 0 or x >= image.get_width() or y >= image.get_height():
		return false
	return image.get_pixel(x, y).a > 0.0


## PLAY pointing left. PLAY's triangle starts one pixel right of the middle
## (its weight is at its flat back); the mirror is moved one pixel right, so
## the left arrow takes the same columns as the right one, as it did when
## both were drawn in code. A column pushed off the edge is dropped: PLAY's
## first column is empty.
static func _step_down() -> Image:
	var play: Image = image_of(Shape.PLAY)
	var image: Image = Image.create_empty(play.get_width(), play.get_height(), false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	for y: int in play.get_height():
		for x: int in play.get_width():
			var mirrored: int = play.get_width() - x
			if mirrored < play.get_width() and play.get_pixel(x, y).a > 0.0:
				image.set_pixel(mirrored, y, play.get_pixel(x, y))
	return image
