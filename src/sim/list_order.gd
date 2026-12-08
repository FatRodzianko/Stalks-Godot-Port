class_name ListOrder
extends RefCounted
## The order to show a list in when the player sorts it by one column: every
## sortable table on the StalkleHeads tabs asks this (decisions.md D371).
##
## Pure: it is handed the column's values and returns positions. A value that
## does not exist - `null`, or a NAN figure such as a P/E with no earnings -
## **sorts last either way**, and equal values keep the order they came in, so
## a list sorted by a column full of ties does not shuffle.


## The positions of `values`, in the order to show them: smallest first, or
## largest first when `descending`. All present values must be of one kind,
## text or number.
static func indices(values: Array, descending: bool) -> Array[int]:
	var present: Array[int] = []
	var missing: Array[int] = []
	for index: int in values.size():
		if is_missing(values[index]):
			missing.append(index)
		else:
			present.append(index)
	# An insertion sort: stable, and these lists are a few dozen lines at most.
	for at: int in range(1, present.size()):
		var moving: int = present[at]
		var slot: int = at
		while slot > 0 and _comes_before(values[moving], values[present[slot - 1]], descending):
			present[slot] = present[slot - 1]
			slot -= 1
		present[slot] = moving
	present.append_array(missing)
	return present


static func is_missing(value: Variant) -> bool:
	if value == null:
		return true
	return value is float and is_nan(value)


static func _comes_before(a: Variant, b: Variant, descending: bool) -> bool:
	if descending:
		return a > b
	return a < b
