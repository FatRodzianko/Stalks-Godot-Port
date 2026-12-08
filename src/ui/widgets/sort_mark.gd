class_name SortMark
extends RefCounted
## The mark on a sorted column's heading: the small white triangle, pointing up
## for smallest first and down for largest first (decisions.md D371). One
## place, so every sortable table marks its column the same way.
##
## **It goes in the slot after the caption, inside the heading's own cell**,
## level with the capitals: a right-aligned caption always keeps one trailing
## space for it (D185), so marking a column moves nothing. The sprite is the
## owner's, drawn as it is: 7 x 8, its triangle 5 wide, flipped for down.


enum Direction { NONE, UP, DOWN }

const TEXTURE: Texture2D = preload("res://assets/sprites/holdings-panel/triangle-smaller_up_white.png")

## The mark's node under its heading.
const NODE_NAME: String = "SortMark"

## A heading cell's padding each side (the Theme's `HeaderCell`), and a
## character's width.
const PADDING: int = 2
const CELL_WIDTH: int = 6

## Where the capitals start below the top of a line of text at the game's
## size: the sprite's top row sits there.
const CAPITALS_TOP: int = 2


## Marks `heading`, whose caption is `caption_chars` long, or clears it.
static func show(heading: Label, caption_chars: int, direction: Direction) -> void:
	var mark: TextureRect = heading.get_node_or_null(NODE_NAME)
	if direction == Direction.NONE:
		if mark != null:
			mark.visible = false
		return
	if mark == null:
		mark = TextureRect.new()
		mark.name = NODE_NAME
		mark.texture = TEXTURE
		mark.stretch_mode = TextureRect.STRETCH_KEEP
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		heading.add_child(mark)
	mark.visible = true
	mark.flip_v = direction == Direction.DOWN
	var size: Vector2 = TEXTURE.get_size()
	if heading.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT:
		# The slot is the caption's trailing space, against the right padding.
		mark.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		mark.offset_left = -(PADDING + CELL_WIDTH)
	else:
		mark.set_anchors_preset(Control.PRESET_TOP_LEFT)
		mark.offset_left = PADDING + caption_chars * CELL_WIDTH
	mark.offset_right = mark.offset_left + size.x
	mark.offset_top = CAPITALS_TOP
	mark.offset_bottom = CAPITALS_TOP + size.y


## What `heading` is marked with. For tests.
static func shown(heading: Label) -> Direction:
	var mark: TextureRect = heading.get_node_or_null(NODE_NAME)
	if mark == null or not mark.visible:
		return Direction.NONE
	if mark.flip_v:
		return Direction.DOWN
	return Direction.UP


static func direction(sorted: bool, descending: bool) -> Direction:
	if not sorted:
		return Direction.NONE
	if descending:
		return Direction.DOWN
	return Direction.UP
