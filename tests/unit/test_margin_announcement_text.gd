extends GutTest
## The words of the MARGIN CALLS section every player sees (decisions.md
## D339): one line per call, forced sale or wipe-out, players in seat order.


func _state() -> GameState:
	var state: GameState = StalksFixture.make_state(10, 2)
	state.players[0].display_name = "Ann"
	state.players[1].display_name = "Bo"
	return state


func _call(player_id: StringName) -> MarginYearChange:
	var change: MarginYearChange = MarginYearChange.new()
	change.player_id = player_id
	change.in_call = true
	change.equity_percent = 24
	change.call_amount = 3120
	return change


func test_a_call_names_the_player_the_equity_and_what_must_be_sold() -> void:
	var state: GameState = _state()
	var lines: Array[PackedStringArray] = MarginAnnouncementText.lines([_call(state.players[0].id)], state)
	assert_eq(lines.size(), 1)
	assert_eq(lines[0][0], "Ann")
	assert_eq(lines[0][1], MarginAnnouncementText.CALL)
	assert_string_contains(lines[0][2], "24%")
	assert_string_contains(lines[0][2], Palette.format_money(3120))


func test_a_wipe_out_says_bankrupt_and_not_a_call() -> void:
	var state: GameState = _state()
	var change: MarginYearChange = MarginYearChange.new()
	change.player_id = state.players[1].id
	change.wiped_out = true
	change.in_call = true
	var lines: Array[PackedStringArray] = MarginAnnouncementText.lines([change], state)
	assert_eq(lines, [PackedStringArray(["Bo", "Wiped out", "Bankrupt"])])


func test_a_forced_sale_lists_each_sale_and_the_total_before_a_call() -> void:
	var state: GameState = _state()
	var stalk: StalkState = state.stalks[0]
	var change: MarginYearChange = _call(state.players[0].id)
	change.forced_sales.append(MarginYearChange.Sale.make(stalk.id, 30, 222))
	var lines: Array[PackedStringArray] = MarginAnnouncementText.lines([change], state)
	assert_eq(lines.size(), 2, "the year's start, then its end")
	assert_eq(lines[0][0], "Ann")
	assert_eq(lines[0][1], MarginAnnouncementText.SALE)
	for part: String in [stalk.definition.board_symbol(), "30", "222", Palette.format_money(6660)]:
		assert_string_contains(lines[0][2], part)
	assert_eq(lines[1][1], MarginAnnouncementText.CALL)


func test_interest_alone_is_not_announced() -> void:
	var state: GameState = _state()
	var change: MarginYearChange = MarginYearChange.new()
	change.player_id = state.players[0].id
	change.interest_added = 80
	assert_eq(MarginAnnouncementText.lines([change], state).size(), 0)


func test_players_come_in_seat_order_whatever_order_the_records_are_in() -> void:
	var state: GameState = _state()
	var lines: Array[PackedStringArray] = MarginAnnouncementText.lines(
		[_call(state.players[1].id), _call(state.players[0].id)], state
	)
	assert_eq(lines[0][0], "Ann")
	assert_eq(lines[1][0], "Bo")
