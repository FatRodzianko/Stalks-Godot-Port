extends GutTest
## `ListOrder`, `TableSort` and the short number forms: the pure parts of the
## table kit (decisions.md D371). No scene; the tables that use them are
## measured in `test_table_layout.gd`.


func test_numbers_sort_smallest_first_and_largest_first() -> void:
	assert_eq(ListOrder.indices([3, 1, 2], false), [1, 2, 0] as Array[int])
	assert_eq(ListOrder.indices([3, 1, 2], true), [0, 2, 1] as Array[int])


func test_text_sorts_a_to_z() -> void:
	assert_eq(ListOrder.indices(["meow", "bbbb", "emtr"], false), [1, 2, 0] as Array[int])


## A figure that does not exist - a P/E with no earnings, a move before the
## first year - goes to the bottom whichever way the column is sorted.
func test_a_missing_value_sorts_last_either_way() -> void:
	var values: Array = [NAN, 5.0, null, 2.0]
	assert_eq(ListOrder.indices(values, false), [3, 1, 0, 2] as Array[int])
	assert_eq(ListOrder.indices(values, true), [1, 3, 0, 2] as Array[int])


## Equal values keep the order they came in, so a list sorted by a column of
## ties - every company holding 0 shares - does not shuffle.
func test_ties_keep_the_order_they_came_in() -> void:
	assert_eq(ListOrder.indices([7, 7, 3, 7], false), [2, 0, 1, 3] as Array[int])
	assert_eq(ListOrder.indices([7, 7, 3, 7], true), [0, 1, 3, 2] as Array[int])


func test_an_unsorted_table_keeps_its_own_order() -> void:
	var sort: TableSort = TableSort.new()
	var rows: Array[Array] = [["b", 2], ["a", 9]]
	assert_false(sort.is_sorted())
	assert_eq(sort.order(rows), [0, 1] as Array[int])


## A first click sorts, the same heading again reverses, and without
## `returns` it goes on flipping between the two.
func test_a_heading_click_sorts_then_reverses() -> void:
	var sort: TableSort = TableSort.new()
	var rows: Array[Array] = [["b", 2], ["a", 9]]
	sort.press(0)
	assert_eq(sort.order(rows), [1, 0] as Array[int], "A to Z")
	sort.press(0)
	assert_true(sort.descending)
	assert_eq(sort.order(rows), [0, 1] as Array[int], "Z to A")
	sort.press(0)
	assert_false(sort.descending, "and back to A to Z")
	assert_eq(sort.column, 0)


## A figure column starts with the largest, which is what a player looks for.
func test_a_figure_column_starts_largest_first() -> void:
	var sort: TableSort = TableSort.new([1])
	var rows: Array[Array] = [["b", 2], ["a", 9]]
	sort.press(1)
	assert_true(sort.descending)
	assert_eq(sort.order(rows), [1, 0] as Array[int])
	sort.press(1)
	assert_false(sort.descending)


## The holdings panel: a third click on the same heading goes back to the
## order bought.
func test_a_third_click_returns_to_the_lists_own_order() -> void:
	var sort: TableSort = TableSort.new([1], true)
	sort.press(1)
	sort.press(1)
	assert_true(sort.is_sorted())
	sort.press(1)
	assert_false(sort.is_sorted())
	assert_eq(sort.column, TableSort.NONE)
	sort.press(0)
	assert_eq(sort.column, 0)
	assert_false(sort.descending)


func test_another_heading_starts_at_its_own_first_order() -> void:
	var sort: TableSort = TableSort.new([1], true)
	sort.press(0)
	sort.press(0)
	sort.press(1)
	assert_eq(sort.column, 1)
	assert_true(sort.descending, "a figure column, so largest first")


# ------------------------------------------------------------ short numbers

func test_a_number_that_fits_is_shown_whole() -> void:
	assert_eq(Palette.short_number(0, 5), "0")
	assert_eq(Palette.short_number(99999, 5), "99999")
	assert_eq(Palette.short_number(999999, 6), "999999")


## Three figures and a letter, cut down and never rounded up: a shortened
## count is never more than the player has.
func test_a_number_too_long_is_cut_to_three_figures() -> void:
	assert_eq(Palette.short_number(999999, 5), "999K")
	assert_eq(Palette.short_number(100000, 5), "100K")
	assert_eq(Palette.short_number(1234567, 5), "1.23M")
	assert_eq(Palette.short_number(12345678, 5), "12.3M")
	assert_eq(Palette.short_number(123456789, 5), "123M")
	assert_eq(Palette.short_number(1999999999, 5), "1.99B")
	assert_eq(Palette.short_number(1005000, 5), "1.00M")
	assert_eq(Palette.short_number(-1234567, 5), "-1.23M")
	assert_eq(Palette.short_number(999999999999, 5), "999B")
	assert_eq(Palette.short_number(1000000000000, 5), "1.00T", "a trillion (D378)")
	assert_eq(Palette.short_number(6555000000000, 5), "6.55T", "this read 6555B")
	assert_eq(Palette.short_number(123456789012345, 5), "123T")
	assert_eq(Palette.short_number(1234567890123456, 5), "1.23Q", "a quadrillion")
	assert_eq(Palette.short_number(9223372036854775807, 5), "9223Q", "the largest int there is")
	assert_eq(Palette.short_number(92233720368547758, 5), "92.2Q", "no overflow working out the decimal")


func test_money_is_whole_while_it_fits_and_short_when_it_does_not() -> void:
	assert_eq(Palette.short_money(7782, 14), "$7,782")
	assert_eq(Palette.short_money(2021999978, 14), "$2,021,999,978")
	assert_eq(Palette.short_money(2021999978, 10), "$2.02B")
	assert_eq(Palette.short_money(-2021999978, 10), "-$2.02B")
	assert_eq(Palette.short_money(43400000000, 14), "$43.4B")
