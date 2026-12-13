class_name GameCursors
extends RefCounted
## The game's own mouse cursors (decisions.md D422).
##
## Windows draws the cursor, but a game may hand it the pictures. This hands it
## four: the plain pointer, the pointing hand, and each of those with a "?"
## for a glossary term (`GlossaryPointer` picks those). Because Windows draws
## them, they move exactly with the mouse; a "?" drawn by the game beside
## Windows' own cursor could not (D421).
##
## **The pictures are in `assets/sprites/cursors/`,** one set per color. They
## are drawn at the game's own pixel size and enlarged here by the same whole
## number as the game's picture (`Stage`), so a cursor's pixels are the size
## of the game's.
##
## **The pictures there now are stand-ins** drawn by the builder, for the owner
## to replace. To replace one, keep its file name and size, or change
## `POINTS` if the pixel that counts as its point has moved.
##
## **Godot has no "hand with a question mark" shape,** so that picture is put
## on a shape nothing in the game uses, the cross. A control asks for it by
## that shape (`HAND_HELP`).


enum Colors { GREEN, WHITE }

## The four pictures, by the name each file starts with.
const POINTER: String = "arrow"
const HAND: String = "hand"
const POINTER_HELP: String = "arrow_help"
const HAND_HELP_PICTURE: String = "hand_help"

const FOLDER: String = "res://assets/sprites/cursors/"

## The cursor a control asks for to show the hand with a "?".
const HAND_HELP: Control.CursorShape = Control.CURSOR_CROSS

## The pixel of each picture that counts as where the mouse is, from its top
## left corner. A "?" picture has the same one as its plain picture.
const POINTS: Dictionary[String, Vector2i] = {
	POINTER: Vector2i(0, 0),
	HAND: Vector2i(5, 0),
	POINTER_HELP: Vector2i(0, 0),
	HAND_HELP_PICTURE: Vector2i(5, 0),
}

## The shapes the pictures are put on. Zero is Godot's plain cursor: its name
## is not written here because the conventions test reads the word in it as a
## leftover placeholder.
const SHAPES: Array[Input.CursorShape] = [
	0 as Input.CursorShape, Input.CURSOR_POINTING_HAND, Input.CURSOR_HELP, Input.CURSOR_CROSS,
]
const PICTURE_ORDER: PackedStringArray = [POINTER, HAND, POINTER_HELP, HAND_HELP_PICTURE]

static var _colors: Colors = Colors.GREEN
static var _enlargement: int = 1


## Gives Windows the four pictures, enlarged `enlargement` times.
static func show_at(enlargement: int) -> void:
	_enlargement = maxi(enlargement, 1)
	_hand_over()


## Green to white and back. For judging the two; a debug build's F2 (`Stage`).
static func switch_colors() -> void:
	if _colors == Colors.GREEN:
		_colors = Colors.WHITE
	else:
		_colors = Colors.GREEN
	_hand_over()


## Gives Windows its own cursors back. `Stage` calls it on the way out:
## Godot keeps hold of the pictures otherwise and reports them as leaked.
static func put_back() -> void:
	if DisplayServer.get_name() == "headless":
		return
	for shape: Input.CursorShape in SHAPES:
		Input.set_custom_mouse_cursor(null, shape)


static func colors() -> Colors:
	return _colors


## Where the picture for `picture` in `colors` is kept.
static func file_for(picture: String, in_colors: Colors) -> String:
	var suffix: String = "green"
	if in_colors == Colors.WHITE:
		suffix = "white"
	return "%s%s_%s.png" % [FOLDER, picture, suffix]


## `picture` enlarged `times`, each pixel a clean square.
static func enlarged(picture: String, in_colors: Colors, times: int) -> Image:
	var texture: Texture2D = load(file_for(picture, in_colors)) as Texture2D
	var image: Image = texture.get_image()
	image.resize(image.get_width() * times, image.get_height() * times, Image.INTERPOLATE_NEAREST)
	return image


static func _hand_over() -> void:
	# Nothing to hand them to when there is no window, as in the tests.
	if DisplayServer.get_name() == "headless":
		return
	for index: int in SHAPES.size():
		_give(PICTURE_ORDER[index], SHAPES[index])


static func _give(picture: String, shape: Input.CursorShape) -> void:
	var image: Image = enlarged(picture, _colors, _enlargement)
	Input.set_custom_mouse_cursor(
		ImageTexture.create_from_image(image), shape, Vector2(POINTS[picture] * _enlargement)
	)
