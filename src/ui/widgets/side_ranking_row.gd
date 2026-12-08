class_name SideRankingRow
extends RankingRow
## One player in StalkleHeads' RANKINGS panel: name, net worth, ready dot
## (decisions.md D371).
##
## **It is the base game's `RankingRow`, laid out for the panel**, the same way
## `SideHoldingRow` is the base game's holding row: this scene has the same
## named parts, so the tags, the hover and the dot's colors are that script's.
## The base game's own board keeps `ranking_row.tscn` untouched.
##
## What this adds is the layout: the name takes what is left, the net worth is
## exactly `NET_WORTH_CHARS` and the dot `READY_CHARS`, and both figures clip,
## so no net worth can widen the panel. One too long is shortened
## (`Palette.short_money`); the hover already says who the player is, and now
## gives the figure whole as well.


## The columns after the name, in characters.
const NET_WORTH_CHARS: int = 11
const READY_CHARS: int = 6

## The ready dot's side, in pixels: one character wide.
const DOT_SIZE: int = 6

@onready var _dot_holder: CenterContainer = %DotHolder


func _ready() -> void:
	_net_worth_label.custom_minimum_size.x = NET_WORTH_CHARS * CellRow.CELL_WIDTH
	_dot_holder.custom_minimum_size.x = READY_CHARS * CellRow.CELL_WIDTH
	_ready_dot.custom_minimum_size = Vector2(DOT_SIZE, DOT_SIZE)


func display(
	player: PlayerState,
	is_local: bool,
	is_ready: bool,
	is_host: bool = false,
	owns: String = "",
) -> void:
	super.display(player, is_local, is_ready, is_host, owns)
	if player.is_bankrupt:
		return
	# One character stays clear of the name.
	var shown: String = Palette.short_money(player.net_worth, NET_WORTH_CHARS - 1)
	_net_worth_label.text = shown
	if shown != Palette.format_money(player.net_worth):
		_net_worth_label.tooltip_text = TermTips.fit(
			"%s\n%s" % [Palette.format_money(player.net_worth), _name_label.tooltip_text]
		)


func net_worth_text() -> String:
	return _net_worth_label.text


## Each cell's left and right edge on screen: name, net worth, dot.
func cell_edges() -> Array[Vector2]:
	var edges: Array[Vector2] = []
	for cell: Control in [_name_label, _net_worth_label, _dot_holder]:
		edges.append(Vector2(cell.global_position.x, cell.global_position.x + cell.size.x))
	return edges
