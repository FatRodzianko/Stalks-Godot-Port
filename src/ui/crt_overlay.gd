class_name CrtOverlay
extends Node
## The optional CRT effect: a material put on the control that shows the game.
##
## It owns no picture of its own. `Stage` draws the game into a `SubViewport`
## and shows it through a `SubViewportContainer`; this hangs the shader on that
## container, so the effect covers exactly the picture and runs at the
## monitor's resolution. Off unless the player turns it on in Settings. See
## docs/decisions.md D94 for the effect and D96 for the display path.
##
## **It used to be a `CanvasLayer` with a full-screen rectangle on it**, reading
## the screen texture. That worked while the whole game was drawn at 640x360,
## and it had to go when the display path was rebuilt. Two reasons, and the
## second is the one that matters:
##
##   * Reading the *screen* means the warp and the vignette frame the window.
##     Once the window stopped being the picture - a letterboxed monitor has
##     black bars around it - the tube's edge was out in the bars rather than
##     around the game.
##   * A rectangle over the whole screen has to be told not to take mouse
##     clicks, and getting that wrong swallows every press in the game
##     including the one that turns the effect off. A material has no such
##     failure mode, because it is not a node in front of anything.
##
## **Nothing else in the game knows it exists.** The settings panel reaches it
## through a group rather than a chain of signals: the panel is used in two
## places and is several nodes deep in both, so bubbling a signal up to the
## root from each of them would mean two new signals and two new handlers in
## scenes with no other reason to know. Volume goes to the `Audio` autoload and
## resolution goes to `DisplayMode`; this is the same idea.
##
## **It also runs the "Jiggle Physics" gag setting (D433)**, because the
## target has one material slot and this already owns it. A click or a scroll
## sets the picture wobbling; the wobble dies away in `JIGGLE_SECONDS`. With
## the CRT effect on, the wobble is part of the CRT shader. With it off, the
## small `JIGGLE_MATERIAL` goes on for the length of the wobble and comes off
## again, so between wobbles the picture is exactly what it is with the
## setting off. Only the picture moves: the controls stay where they were laid
## out, and a click lands where the control really is.
##
## **What wobbles is the control that was clicked (D434)**: a button, a text
## box, a row. A scroll wobbles the whole list being scrolled. The elements
## near the click wobble too, each as one piece, weaker and a little later the
## further away they are (D435, `JiggleNeighbors`). A click on empty space, or
## on something as big as a whole panel, wobbles only what is near it.
##
## **And it runs "Colorblind Mode" (D456)**, for the same reason: the one
## material slot. With neither of the others drawing, the swap goes straight on
## the target. With one of them drawing, the swap is drawn into a small picture
## of its own first and the other reads that instead of the game's, so the CRT
## and wobble shaders know nothing about it. Off, that picture is not drawn.


## How the settings panel finds this without knowing where it is.
const GROUP: String = "crt_overlay"

## The effect itself. A resource rather than a material built in code, so the
## shader it points at is visible in a diff.
const MATERIAL: ShaderMaterial = preload("res://src/ui/crt_screen.tres")

## The wobble on its own, for while the CRT effect is off.
const JIGGLE_MATERIAL: ShaderMaterial = preload("res://src/ui/jiggle_screen.tres")

## The color swap of "Colorblind Mode".
const COLORBLIND_MATERIAL: ShaderMaterial = preload("res://src/ui/colorblind_screen.tres")

## How long one wobble takes to die away, in seconds.
const JIGGLE_SECONDS: float = 0.5

## How far, in source pixels, the wobble pushes a row at its peak with the
## slider at 100%. At 50% (the default) it is half that.
const JIGGLE_MOST_PIXELS: float = 10.0

## A clicked control bigger than this share of the picture is a panel or a
## screen, not an element, and does not squiggle as one. A scrolled list is
## exempt: scrolling it is the point.
const LARGEST_ELEMENT_SHARE: float = 1.0 / 3.0


## What the effect is drawn on: the control showing the game's picture. Set by
## whoever builds this, before it enters the tree.
var target: CanvasItem

## The picture to read. The same image the target is already drawing, handed
## over explicitly because the shader takes it as a uniform rather than reading
## the built-in `TEXTURE` — see the note at the top of `crt_screen.gdshader`.
var source: Texture2D

## How many times the picture is enlarged to fill the window. The shader needs
## it to know how wide one screen pixel is in the picture's own terms.
var enlargement: int = 1

## The viewport the game is drawn in, for which control is under the pointer
## and where the pointer is in picture pixels. Null in a test that builds this
## on its own; then a click squiggles nothing.
var game_viewport: Viewport

## What was asked for, which is the truth even in a headless run where there is
## nothing to draw on.
var _wanted: bool = false

## Whether "Jiggle Physics" is ticked, and its slider, 0 to 100.
var _jiggle_wanted: bool = UserSettings.DEFAULT_JIGGLE_PHYSICS
var _jiggle_percent: int = UserSettings.DEFAULT_JIGGLE_AMOUNT

## Whether "Colorblind Mode" is ticked.
var _colorblind_wanted: bool = UserSettings.DEFAULT_COLORBLIND_MODE

## The game's picture with its colors swapped, for the CRT effect and the
## wobble to read. Built the first time the setting is on; null until then.
var _swapped: SubViewport

## The materials that still have to be drawn once, so that the graphics driver
## compiles them at launch. One a frame, first in the list first. See `warm_up`.
var _to_warm: Array[ShaderMaterial] = []

## How much of the current wobble is left: one just after a click, zero when
## the picture is still.
var _jiggle_energy: float = 0.0

## Where the mouse last was, in picture pixels, from its own events. **Not
## `Viewport.get_mouse_position`**, which answers with the machine's real
## pointer: the shot tools send clicks of their own, and their neighbors were
## picked around wherever the mouse happened to be lying.
var _pointer: Vector2 = Vector2.ZERO

## Seconds since the wobble started, for when each neighbor joins in. Not
## simply what is left of the energy: a drag or a spinning wheel starts the
## same wobble over and over, and neighbors that waited from zero each time
## would never move.
var _jiggle_age: float = 0.0

## The control that squiggles, in picture pixels, or an empty rect.
var _jiggle_rect: Rect2 = Rect2()

## The elements near the click that squiggle too, and for each its share of the
## strength and its delay (`JiggleNeighbors.sway`). Always `MOST` long, as the
## shader's arrays are; the spare places are empty.
var _neighbor_rects: PackedVector4Array = _empty_rects()
var _neighbor_sways: PackedVector2Array = _empty_sways()


## **Runs while the game is paused, too.** The pause menu has the setting on
## it, and a wobble that froze half-way when the game paused would look broken.
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(GROUP)
	set_process(false)
	_put_it_on_or_take_it_off()


## **Watched, never taken.** The event goes on to whatever was clicked exactly
## as if this were not here; it only starts a wobble.
func _input(event: InputEvent) -> void:
	var mouse: InputEventMouse = event as InputEventMouse
	if mouse != null:
		_pointer = _in_the_picture(mouse.position)
	if not _jiggle_wanted:
		return
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button != null and button.pressed:
		kick_at_pointer(_is_wheel(button))


## Lets the wobble run down. Only called while there is one.
func _process(delta: float) -> void:
	advance_jiggle(delta)


## Turns the effect on or off wherever it is in this tree.
##
## A no-op when there is none, which is what a widget built on its own in a
## test looks like.
static func apply(tree: SceneTree, on: bool) -> void:
	for node: Node in tree.get_nodes_in_group(GROUP):
		var overlay: CrtOverlay = node as CrtOverlay
		if overlay != null:
			overlay.enable(on)


func enable(on: bool) -> void:
	_wanted = on
	_put_it_on_or_take_it_off()


func is_enabled() -> bool:
	return _wanted


## Turns "Colorblind Mode" on or off wherever this is in the tree.
static func apply_colorblind(tree: SceneTree, on: bool) -> void:
	for node: Node in tree.get_nodes_in_group(GROUP):
		var overlay: CrtOverlay = node as CrtOverlay
		if overlay != null:
			overlay.enable_colorblind(on)


func enable_colorblind(on: bool) -> void:
	_colorblind_wanted = on
	_put_it_on_or_take_it_off()


func is_colorblind_enabled() -> bool:
	return _colorblind_wanted


## Draws the CRT material for one frame, then the jiggle material for one frame
## with no wobble in it, then the color swap for one.
##
## **The driver compiles a shader the first time it is drawn**, and that froze
## the game for about 130 ms when a player first ticked the CRT box (D437), and
## about 50 ms at the first wobble (D436). Called by `Stage` at launch, where
## nobody sees it: the splash has only begun to fade in, and black through the
## CRT shader is black. With the CRT effect on, the other two wait until that is
## switched off.
func warm_up() -> void:
	_to_warm = [MATERIAL, JIGGLE_MATERIAL, COLORBLIND_MATERIAL]
	_put_it_on_or_take_it_off()


## Switches "Jiggle Physics" on or off, at a strength of 0 to 100, wherever it
## is in this tree. Starts a wobble when it is on, so a player moving the
## slider sees what the new strength looks like.
static func apply_jiggle(tree: SceneTree, on: bool, percent: int) -> void:
	for node: Node in tree.get_nodes_in_group(GROUP):
		var overlay: CrtOverlay = node as CrtOverlay
		if overlay == null:
			continue
		overlay.enable_jiggle(on, percent)
		if on:
			overlay.kick_at_pointer(false)


## Switching it off stops a wobble that is under way, at once.
func enable_jiggle(on: bool, percent: int) -> void:
	_jiggle_wanted = on
	_jiggle_percent = clampi(percent, 0, 100)
	if not on:
		_jiggle_energy = 0.0
		set_process(false)
	_put_it_on_or_take_it_off()


func is_jiggle_enabled() -> bool:
	return _jiggle_wanted


## How much of the current wobble is left, 0 to 1. For tests.
func jiggle_energy() -> float:
	return _jiggle_energy


## The control that squiggles, in picture pixels; empty when none does. For
## tests.
func jiggle_rect() -> Rect2:
	return _jiggle_rect


## Starts a wobble on whatever is under the pointer and what is near it.
## `wheel` is true for a scroll, which squiggles the list being scrolled.
func kick_at_pointer(wheel: bool) -> void:
	if game_viewport == null:
		kick_jiggle()
		return
	var picture: Vector2 = game_viewport.get_visible_rect().size
	var hovered: Control = game_viewport.gui_get_hovered_control()

	var rect: Rect2 = element_rect(hovered, wheel, picture)
	var element: Control = null
	if rect.has_area():
		element = _element(hovered, wheel)
	kick_jiggle(rect, _pointer, JiggleNeighbors.near(game_viewport, element, _pointer))


## What squiggles when `control` is clicked, or scrolled over if `wheel`: its
## rectangle in picture pixels, or an empty one when nothing should.
##
## A scroll squiggles the nearest scrolling list around the pointer, at any
## size. A click squiggles the control itself, unless it is bigger than
## `LARGEST_ELEMENT_SHARE` of the picture: that is a panel or a whole screen,
## and squiggling it would be the whole-screen wobble again.
static func element_rect(control: Control, wheel: bool, picture: Vector2) -> Rect2:
	if control == null:
		return Rect2()
	var element: Control = _element(control, wheel)
	var rect: Rect2 = element.get_global_rect()
	if wheel and element is ScrollContainer:
		return rect
	if rect.get_area() > picture.x * picture.y * LARGEST_ELEMENT_SHARE:
		return Rect2()
	return rect


## Starts a wobble, or starts the running one again at full strength. `rect`
## is what squiggles, in picture pixels (empty for nothing), `origin` is where
## the click was, and `neighbors` are the elements near it that join in.
func kick_jiggle(
	rect: Rect2 = Rect2(), origin: Vector2 = Vector2.ZERO, neighbors: Array[Rect2] = []
) -> void:
	if not _jiggle_wanted:
		return
	if _jiggle_energy <= 0.0 or rect != _jiggle_rect:
		_jiggle_age = 0.0
	_jiggle_rect = rect
	_neighbor_rects = _empty_rects()
	_neighbor_sways = _empty_sways()
	for index: int in mini(neighbors.size(), JiggleNeighbors.MOST):
		_neighbor_rects[index] = _as_vector(neighbors[index])
		_neighbor_sways[index] = JiggleNeighbors.sway(neighbors[index], origin)
	_jiggle_energy = 1.0
	set_process(true)
	_put_it_on_or_take_it_off()


## Moves the wobble on by `delta` seconds. When it reaches zero the jiggle
## material comes off, and nothing runs again until the next click.
func advance_jiggle(delta: float) -> void:
	if _jiggle_energy <= 0.0:
		set_process(false)
		return
	_jiggle_age += delta
	_jiggle_energy = maxf(_jiggle_energy - delta / JIGGLE_SECONDS, 0.0)
	if _jiggle_energy <= 0.0:
		set_process(false)
	_put_it_on_or_take_it_off()


## **The filter is switched with the effect, and that is not optional.**
##
## A `CanvasItem`'s `texture_filter` overrides the `filter_linear` hint on the
## shader's own sampler, so with the target left on nearest the shader samples
## nearest no matter what it asks for - and its edge reconstruction, which
## works by nudging where it reads from, does nothing at all. The picture then
## comes out as a plain nearest upscale with a stair-step in every line the
## tube bends, which is exactly how it was reported.
##
## It is the opposite with the effect off: there the target draws the picture
## itself at a whole multiple, where nearest is the only right answer and
## linear would soften every letter for nothing.
##
## **The jiggle never changes the filter.** Its shift is whole source pixels,
## so nearest is still right with the CRT effect off, and with it on the CRT
## shader does its own sampling as before.
func _put_it_on_or_take_it_off() -> void:
	if target == null:
		return
	if source != null:
		var picture: Texture2D = _picture_to_read()
		MATERIAL.set_shader_parameter("picture", picture)
		JIGGLE_MATERIAL.set_shader_parameter("picture", picture)
		COLORBLIND_MATERIAL.set_shader_parameter("picture", source)
	if _colorblind_wanted:
		# Until then its lists are empty and it swaps nothing, so the one frame
		# it is drawn for at launch looks the same with the setting off.
		ColorblindColors.hand_to(COLORBLIND_MATERIAL)
	MATERIAL.set_shader_parameter("enlargement", float(enlargement))
	var pixels: float = JIGGLE_MOST_PIXELS * float(_jiggle_percent) / 100.0

	for material: ShaderMaterial in [MATERIAL, JIGGLE_MATERIAL]:
		material.set_shader_parameter("jiggle_pixels", pixels)
		material.set_shader_parameter("jiggle_energy", _jiggle_energy)
		material.set_shader_parameter("jiggle_age", _jiggle_age)
		material.set_shader_parameter("jiggle_rect", _as_vector(_jiggle_rect))
		material.set_shader_parameter("jiggle_neighbor_rects", _neighbor_rects)
		material.set_shader_parameter("jiggle_neighbor_sways", _neighbor_sways)
	var now: ShaderMaterial = _material_now()
	target.material = now
	target.texture_filter = _filter_for(_wanted)
	if _to_warm.has(now) and not RenderingServer.frame_post_draw.is_connected(_on_warm_up_drawn):
		RenderingServer.frame_post_draw.connect(_on_warm_up_drawn, CONNECT_ONE_SHOT)


## What the CRT effect and the wobble read: the game's own picture, or the one
## with its colors swapped while "Colorblind Mode" is on.
func _picture_to_read() -> Texture2D:
	if not _colorblind_wanted:
		if _swapped != null:
			_swapped.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return source
	if _swapped == null:
		_build_the_swapped_picture()
	_swapped.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	return _swapped.get_texture()


## A picture the size of the game's, holding one rectangle that draws the game
## through the color swap.
func _build_the_swapped_picture() -> void:
	_swapped = SubViewport.new()
	_swapped.size = Vector2i(source.get_size())
	_swapped.disable_3d = true
	_swapped.gui_disable_input = true
	var rect: ColorRect = ColorRect.new()
	rect.size = source.get_size()
	rect.material = COLORBLIND_MATERIAL
	# A blend of two colors is neither of them, and would not be swapped.
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_swapped.add_child(rect)
	add_child(_swapped)


## Crosses off whichever material the frame really drew, which is not always the
## one it was connected for: a setting may have changed in between.
func _on_warm_up_drawn() -> void:
	_to_warm.erase(_material_now())
	_put_it_on_or_take_it_off()


## The CRT material whenever the CRT effect is on, wobbling or not; the jiggle
## material while a wobble runs without it; at launch, whatever `warm_up` still
## has to draw; then the color swap if "Colorblind Mode" is on; otherwise none
## at all, which is the picture exactly as it is with every setting off.
func _material_now() -> ShaderMaterial:
	if _wanted:
		return MATERIAL
	if _jiggle_energy > 0.0:
		return JIGGLE_MATERIAL
	if not _to_warm.is_empty():
		return _to_warm[0]
	if _colorblind_wanted:
		return COLORBLIND_MATERIAL
	return null


func _filter_for(effect_on: bool) -> CanvasItem.TextureFilter:
	if effect_on:
		return CanvasItem.TEXTURE_FILTER_LINEAR
	return CanvasItem.TEXTURE_FILTER_NEAREST


## A point in the window as a point in the 640x360 picture.
func _in_the_picture(at: Vector2) -> Vector2:
	if target == null:
		return at
	return target.get_global_transform_with_canvas().affine_inverse() * at / float(enlargement)


static func _as_vector(rect: Rect2) -> Vector4:
	return Vector4(rect.position.x, rect.position.y, rect.size.x, rect.size.y)


static func _empty_rects() -> PackedVector4Array:
	var rects: PackedVector4Array = PackedVector4Array()
	rects.resize(JiggleNeighbors.MOST)
	return rects


static func _empty_sways() -> PackedVector2Array:
	var sways: PackedVector2Array = PackedVector2Array()
	sways.resize(JiggleNeighbors.MOST)
	return sways


## The control a click or a scroll on `control` is really about: the list
## around it for a scroll, if there is one, and otherwise itself.
static func _element(control: Control, wheel: bool) -> Control:
	if wheel:
		var list: ScrollContainer = _scroll_container_around(control)
		if list != null:
			return list
	return control


static func _scroll_container_around(control: Control) -> ScrollContainer:
	var node: Node = control
	while node != null:
		if node is ScrollContainer:
			return node as ScrollContainer
		node = node.get_parent()
	return null


static func _is_wheel(button: InputEventMouseButton) -> bool:
	return button.button_index in [
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT,
	]
