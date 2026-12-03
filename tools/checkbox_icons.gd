extends SceneTree
## Draws the checkbox icons the shared theme uses (decisions.md D313), and the
## round radio ones a dropdown's list marks its choice with (D315), and
## saves them as PNGs in `assets/sprites/ui/`. Run it again after changing a
## colour below or in `Palette`, then re-import.
##
## **Why drawn by a script.** Godot's own checkbox is a white box with a black
## tick, which looked like it came from another program. These are 10 by 10
## pixels in the game's colours: a one-pixel frame like a button's, and a solid
## square inside when ticked, like a terminal's `[■]`. Drawing them here means
## the colours come from `Palette` by name rather than being picked by eye, and
## the pictures can be made again exactly.
##
## From the project root, in PowerShell:
##
##     & $g --headless --path . --script res://tools/checkbox_icons.gd
##     & $g --headless --import
##
## A developer tool: `tools/` is not exported.

const SIZE: int = 10
## The square inside a ticked box: 4 by 4, three pixels in from each edge.
const MARK_FROM: int = 3
const MARK_SIZE: int = 4
const OUT_DIR: String = "res://assets/sprites/ui"
## The radio ring: pixels whose centre is within OUTER of the icon's centre
## are drawn, the frame being those further than INNER; the dot is those
## within DOT. Gives a ring one pixel thick and a dot four pixels across.
const OUTER: float = 5.0
const INNER: float = 3.9
const DOT: float = 1.6


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_save("checkbox_unchecked", Palette.BORDER_STRONG, Palette.SURFACE, Color.TRANSPARENT)
	_save("checkbox_checked", Palette.ACCENT, Palette.SURFACE, Palette.ACCENT)
	_save("checkbox_unchecked_disabled", Palette.BORDER, Palette.BACKGROUND, Color.TRANSPARENT)
	_save("checkbox_checked_disabled", Palette.BORDER, Palette.BACKGROUND, Palette.TEXT_FAINT)
	_save_radio("radio_unchecked", Palette.BORDER_STRONG, Palette.SURFACE, Color.TRANSPARENT)
	_save_radio("radio_checked", Palette.ACCENT, Palette.SURFACE, Palette.ACCENT)
	_save_radio("radio_unchecked_disabled", Palette.BORDER, Palette.BACKGROUND, Color.TRANSPARENT)
	_save_radio("radio_checked_disabled", Palette.BORDER, Palette.BACKGROUND, Palette.TEXT_FAINT)
	quit()


## One icon: `frame` around the edge, `fill` inside, and `mark` as the square
## when it is not transparent.
func _save(file_name: String, frame: Color, fill: Color, mark: Color) -> void:
	var image: Image = Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	image.fill(fill)
	for at: int in SIZE:
		image.set_pixel(at, 0, frame)
		image.set_pixel(at, SIZE - 1, frame)
		image.set_pixel(0, at, frame)
		image.set_pixel(SIZE - 1, at, frame)
	if mark.a > 0.0:
		image.fill_rect(Rect2i(MARK_FROM, MARK_FROM, MARK_SIZE, MARK_SIZE), mark)
	_write(image, file_name)


## The round one: the same colours as `_save`, drawn as a ring with a dot,
## and transparent outside the ring.
func _save_radio(file_name: String, frame: Color, fill: Color, mark: Color) -> void:
	var image: Image = Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var centre: Vector2 = Vector2(SIZE, SIZE) * 0.5
	for y: int in SIZE:
		for x: int in SIZE:
			var distance: float = (Vector2(x, y) + Vector2(0.5, 0.5)).distance_to(centre)
			var colour: Color = Color.TRANSPARENT
			if distance > OUTER:
				colour = Color.TRANSPARENT
			elif distance > INNER:
				colour = frame
			elif distance <= DOT and mark.a > 0.0:
				colour = mark
			else:
				colour = fill
			image.set_pixel(x, y, colour)
	_write(image, file_name)


func _write(image: Image, file_name: String) -> void:
	var path: String = "%s/%s.png" % [OUT_DIR, file_name]
	var error: Error = image.save_png(path)
	print("%s: %s" % [path, error_string(error)])
