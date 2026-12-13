extends GutTest
## The game's own mouse cursors (decisions.md D422).
##
## **The cursor itself cannot be seen by a test**: Windows draws it, and there
## is no window here. These cover what would otherwise fail silently: a picture
## missing for one color, a point outside its picture, and an enlargement that
## is not clean. manual-testing.md section CR is the check by eye.


const PICTURES: PackedStringArray = [
	GameCursors.POINTER, GameCursors.HAND,
	GameCursors.POINTER_HELP, GameCursors.HAND_HELP_PICTURE,
]


func test_every_picture_exists_in_both_colors() -> void:
	for picture: String in PICTURES:
		for colors: GameCursors.Colors in [GameCursors.Colors.GREEN, GameCursors.Colors.WHITE]:
			var file: String = GameCursors.file_for(picture, colors)
			assert_true(ResourceLoader.exists(file), file)


func test_every_point_is_inside_its_picture() -> void:
	for picture: String in PICTURES:
		var image: Image = GameCursors.enlarged(picture, GameCursors.Colors.GREEN, 1)
		var point: Vector2i = GameCursors.POINTS[picture]
		assert_true(Rect2i(Vector2i.ZERO, image.get_size()).has_point(point), picture)


func test_a_help_picture_has_the_point_of_its_plain_one() -> void:
	assert_eq(GameCursors.POINTS[GameCursors.POINTER_HELP], GameCursors.POINTS[GameCursors.POINTER])
	assert_eq(GameCursors.POINTS[GameCursors.HAND_HELP_PICTURE], GameCursors.POINTS[GameCursors.HAND])


## The plain picture must not move when the "?" is added, or the cursor would
## jump as it changed.
func test_a_help_picture_keeps_its_plain_picture_where_it_was() -> void:
	for pair: Array in [[GameCursors.POINTER, GameCursors.POINTER_HELP], [GameCursors.HAND, GameCursors.HAND_HELP_PICTURE]]:
		var plain: Image = GameCursors.enlarged(pair[0], GameCursors.Colors.GREEN, 1)
		var help: Image = GameCursors.enlarged(pair[1], GameCursors.Colors.GREEN, 1)
		var moved: int = 0
		for y: int in plain.get_height():
			for x: int in plain.get_width():
				if plain.get_pixel(x, y).a > 0.0 and plain.get_pixel(x, y) != help.get_pixel(x, y):
					moved += 1
		assert_eq(moved, 0, pair[1])


func test_a_picture_is_enlarged_by_a_whole_number_of_clean_squares() -> void:
	var once: Image = GameCursors.enlarged(GameCursors.HAND, GameCursors.Colors.WHITE, 1)
	var thrice: Image = GameCursors.enlarged(GameCursors.HAND, GameCursors.Colors.WHITE, 3)
	assert_eq(thrice.get_size(), once.get_size() * 3)
	assert_eq(thrice.get_pixel(17, 4), once.get_pixel(5, 1))
	assert_eq(thrice.get_pixel(15, 3), once.get_pixel(5, 1))


## Windows refuses a cursor larger than this, and the largest window enlarges
## the picture six times.
func test_the_largest_cursor_fits_what_windows_allows() -> void:
	for picture: String in PICTURES:
		var image: Image = GameCursors.enlarged(picture, GameCursors.Colors.GREEN, 6)
		assert_lte(maxi(image.get_width(), image.get_height()), 256, picture)


func test_switching_colors_twice_comes_back() -> void:
	var before: GameCursors.Colors = GameCursors.colors()
	GameCursors.switch_colors()
	assert_ne(GameCursors.colors(), before)
	GameCursors.switch_colors()
	assert_eq(GameCursors.colors(), before)
