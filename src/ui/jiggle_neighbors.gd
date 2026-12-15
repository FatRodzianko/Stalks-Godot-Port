class_name JiggleNeighbors
extends RefCounted
## Which elements near a click jiggle along with it, for the "Jiggle Physics"
## gag setting (docs/decisions.md D433 to D435).
##
## **An element is the biggest piece that still reads as one thing**: going
## down the tree from the top, the first control no taller than a table row.
## So a stalk row jiggles whole rather than as a name, a price and a button,
## and a panel is passed over in favor of the rows inside it. When the click
## was inside a row, that row is looked into instead, so the amount box beside
## a clicked BUY jiggles on its own.
##
## Nothing here moves a control or changes one. It reads where they are.


## The most that jiggle at once. `jiggle.gdshaderinc` has the same number.
const MOST: int = 12

## How far from the click, in picture pixels, anything still jiggles.
const REACH: float = 90.0

## The share of the clicked element's jiggle a neighbor right beside the click
## gets. It falls to nothing at `REACH`.
const STRONGEST: float = 0.8

## How fast the jiggle passes outwards, in picture pixels a second: a neighbor
## starts this much later than the click.
const SPREAD_SPEED: float = 400.0

## The tallest thing that counts as one piece, in picture pixels: a table row
## or a settings row.
const TALLEST: float = 24.0

## Buttons and text are one piece however they are laid out, up to this tall.
const TALLEST_LEAF: float = 48.0


## The elements near `origin`, nearest first, in picture pixels.
##
## `clicked` is the control that jiggles for itself, or null; it, everything
## inside it and everything it is inside of are left out. `root` is the
## viewport the game is drawn in.
static func near(root: Node, clicked: Control, origin: Vector2) -> Array[Rect2]:
	var found: Array[Rect2] = []
	for child: Node in root.get_children():
		_collect(child, clicked, Rect2(Vector2.ZERO, Vector2(1e6, 1e6)), found)
	# An open dropdown list is a window drawn over everything.
	var viewport: Viewport = root as Viewport
	if viewport != null:
		for window: Window in viewport.get_embedded_subwindows():
			_drop_covered(found, Rect2(window.position, window.size))

	var close: Array[Rect2] = []
	for rect: Rect2 in found:
		if distance(rect, origin) < REACH:
			close.append(rect)
	close.sort_custom(_is_nearer.bind(origin))
	return close.slice(0, MOST)


## How far `origin` is from the nearest part of `rect`; zero inside it.
static func distance(rect: Rect2, origin: Vector2) -> float:
	return origin.distance_to(origin.clamp(rect.position, rect.end))


## How hard and how late a neighbor jiggles: its share of the clicked
## element's strength, and its delay in seconds.
static func sway(rect: Rect2, origin: Vector2) -> Vector2:
	var away: float = distance(rect, origin)
	return Vector2(STRONGEST * maxf(1.0 - away / REACH, 0.0), away / SPREAD_SPEED)


## Children come after their parents and later siblings are drawn on top, so
## walking in tree order means anything met later covers what was met before.
static func _collect(node: Node, clicked: Control, clip: Rect2, found: Array[Rect2]) -> void:
	if node is Window:
		return
	var control: Control = node as Control
	if control == null:
		for child: Node in node.get_children():
			_collect(child, clicked, clip, found)
		return
	if not control.visible:
		return
	var rect: Rect2 = control.get_global_rect()
	var seen: Rect2 = rect.intersection(clip)
	var holds_the_click: bool = clicked != null and (control == clicked or control.is_ancestor_of(clicked))
	if _covers(control):
		_drop_covered(found, seen)
	if control == clicked:
		return
	if not holds_the_click and _is_one_piece(control, rect):
		if seen.has_area() and _draws_something(control):
			_drop_covered(found, seen)
			found.append(seen)
		return
	var inner_clip: Rect2 = clip
	if control.clip_contents:
		inner_clip = seen
	for child: Node in control.get_children():
		_collect(child, clicked, inner_clip, found)


## A panel, or anything that takes the mouse, hides what was drawn before it:
## the board behind the pause menu must not jiggle through it.
static func _covers(control: Control) -> bool:
	return control is PanelContainer or control is Panel or control.mouse_filter == Control.MOUSE_FILTER_STOP


static func _drop_covered(found: Array[Rect2], cover: Rect2) -> void:
	for index: int in range(found.size() - 1, -1, -1):
		if found[index].intersects(cover):
			found.remove_at(index)


static func _is_one_piece(control: Control, rect: Rect2) -> bool:
	if control is BaseButton or control is Label:
		return rect.size.y <= TALLEST_LEAF
	return rect.size.y <= TALLEST


## Rules, backgrounds and empty spacers would use up a place and show nothing.
static func _draws_something(control: Control) -> bool:
	if control is Separator or control is ColorRect or control is ScrollBar:
		return false
	var label: Label = control as Label
	if label != null:
		return not label.text.is_empty()
	if control is Container and not control is PanelContainer:
		for child: Node in control.get_children():
			var inside: Control = child as Control
			if inside != null and inside.visible and _draws_something(inside):
				return true
		return false
	return control.get_class() != "Control" or control.get_script() != null


static func _is_nearer(a: Rect2, b: Rect2, origin: Vector2) -> bool:
	return distance(a, origin) < distance(b, origin)
