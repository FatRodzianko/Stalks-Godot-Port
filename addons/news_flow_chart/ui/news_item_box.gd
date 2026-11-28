@tool
class_name NewsItemBox
extends GraphNode
## One news item on the News Flow Chart: a box showing its kind (the title),
## its id, its conditions and the first words of its headline or text
## (docs/news-flow-chart.md §2). Arrows come in at the top, from the items it
## requires, and go out at the bottom, to the items that require it.
##
## It has one dot at the top middle and one at the bottom middle, where an arrow
## is drawn from with the mouse (decisions.md D227). Godot's `GraphNode` only
## puts its dots on the left and right sides, so it is given one slot as usual,
## its side dots are not drawn (`_draw_port`), and these two are drawn instead.
## `NewsChartCanvas` makes them the places that answer the mouse.
##
## **A second slot, on the conditions label, keeps its side dots** (decisions.md
## D244): the left and right dots of a same-year arrow, which runs from the
## right of the item required in the same year to the left of the one that
## requires it. They are a different port type and color, so Godot joins a
## side dot only to a side dot.
##
## A reusable widget: it knows its item and nothing about the chart holding
## it. Its node name is the item's id, which is what `GraphEdit` arrows name.
## A right-click on it says so (`menu_requested`); the chart decides what to
## offer. `@tool` because it runs inside the editor, in the News Flow tab.


## The box was right-clicked, at `screen_position` on the screen.
signal menu_requested(id: StringName, screen_position: Vector2)

## The slot, on the id label, that every earlier-year arrow joins.
const LINK_SLOT: int = 0
## The slot, on the conditions label, that every same-year arrow joins; and
## its port's number on each side (the second port, after the link slot's).
const SAME_YEAR_SLOT: int = 1
const SAME_YEAR_PORT: int = 1
## Its port type: not 0, so Godot never joins it to a top or bottom dot.
const SAME_YEAR_TYPE: int = 1
## Its dots' and arrows' color. An editor tool, not the game, so not the
## game's theme.
const SAME_YEAR_COLOR: Color = Color(0.35, 0.8, 1.0)

## The id of the item shown.
var item_id: StringName = &""

@onready var _id_label: Label = %IdLabel
@onready var _conditions_label: Label = %ConditionsLabel
@onready var _words_label: Label = %WordsLabel


func _ready() -> void:
	set_slot_enabled_left(LINK_SLOT, true)
	set_slot_enabled_right(LINK_SLOT, true)
	set_slot(SAME_YEAR_SLOT, true, SAME_YEAR_TYPE, SAME_YEAR_COLOR, true, SAME_YEAR_TYPE, SAME_YEAR_COLOR)
	resized.connect(queue_redraw)


func _draw() -> void:
	var dot: Texture2D = get_theme_icon(&"port", &"GraphNode")
	var half: Vector2 = dot.get_size() / 2.0
	draw_texture(dot, top_dot(size) - half, get_slot_color_left(LINK_SLOT))
	draw_texture(dot, bottom_dot(size) - half, get_slot_color_right(LINK_SLOT))


## A right-click asks for the box's menu. The box takes the click, so it does
## not reach the chart, whose own right-click menu is for empty space.
func _gui_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_RIGHT:
		return
	accept_event()
	menu_requested.emit(item_id, get_screen_transform() * click.position)


## The link slot's side dots are not drawn: `_draw` draws the top and bottom
## ones. The same-year slot's are drawn where Godot puts them.
func _draw_port(slot_index: int, at: Vector2i, _left: bool, color: Color) -> void:
	if slot_index != SAME_YEAR_SLOT:
		return
	var dot: Texture2D = get_theme_icon(&"port", &"GraphNode")
	draw_texture(dot, Vector2(at) - dot.get_size() / 2.0, color)


## Where the top dot is, inside a box of `box_size`: arrows come in here.
static func top_dot(box_size: Vector2) -> Vector2:
	return Vector2(box_size.x / 2.0, 0.0)


## Where the bottom dot is: arrows go out here.
static func bottom_dot(box_size: Vector2) -> Vector2:
	return Vector2(box_size.x / 2.0, box_size.y)


## Fills the box from `line`. Call once the box is in the tree.
func show_item(line: Resource) -> void:
	item_id = line.get("id")
	title = NewsItemSummary.kind_name(line)
	_id_label.text = String(item_id)
	_conditions_label.text = NewsItemSummary.conditions(line)
	_words_label.text = NewsItemSummary.first_words(line)


func id_text() -> String:
	return _id_label.text


func conditions_text() -> String:
	return _conditions_label.text


func words_text() -> String:
	return _words_label.text
