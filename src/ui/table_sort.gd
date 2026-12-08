class_name TableSort
extends RefCounted
## Which column a table is sorted by, and which way: what a click on a heading
## changes (decisions.md D371). Presentation only, like the Exchange's sort: it
## lives in the node that owns the table and never travels.
##
## A first click on a heading sorts by it; the same heading again reverses it.
## With `returns` set, a third click goes back to the list's own order (the
## holdings panel: the order bought).


## The sorted column, or `NONE` for the list's own order.
const NONE: int = -1

var column: int = NONE
var descending: bool = false

## Whether a third click on the same heading returns to the list's own order.
var returns: bool = false

## Columns whose first click puts the largest first: figures, where the
## biggest is what a player looks for. The rest start smallest first, A to Z.
var _largest_first: Dictionary[int, bool] = {}


func _init(largest_first_columns: Array[int] = [], third_click_returns: bool = false) -> void:
	for each: int in largest_first_columns:
		_largest_first[each] = true
	returns = third_click_returns


## A click on `pressed`'s heading.
func press(pressed: int) -> void:
	var first: bool = _largest_first.get(pressed, false)
	if column != pressed:
		column = pressed
		descending = first
	elif descending == first:
		descending = not first
	elif returns:
		column = NONE
		descending = false
	else:
		descending = first


func is_sorted() -> bool:
	return column != NONE


## The positions to show `rows` in, where each row is its columns' values.
## The rows' own order when unsorted.
func order(rows: Array[Array]) -> Array[int]:
	if column == NONE:
		var own: Array[int] = []
		for index: int in rows.size():
			own.append(index)
		return own
	var values: Array = []
	for row: Array in rows:
		values.append(row[column])
	return ListOrder.indices(values, descending)
