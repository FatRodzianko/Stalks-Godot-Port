extends SceneTree
## Draws the four checkbox icons the shared theme uses (decisions.md D313) and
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


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_save("checkbox_unchecked", Palette.BORDER_STRONG, Palette.SURFACE, Color.TRANSPARENT)
	_save("checkbox_checked", Palette.ACCENT, Palette.SURFACE, Palette.ACCENT)
	_save("checkbox_unchecked_disabled", Palette.BORDER, Palette.BACKGROUND, Color.TRANSPARENT)
	_save("checkbox_checked_disabled", Palette.BORDER, Palette.BACKGROUND, Palette.TEXT_FAINT)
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
	var path: String = "%s/%s.png" % [OUT_DIR, file_name]
	var error: Error = image.save_png(path)
	print("%s: %s" % [path, error_string(error)])
