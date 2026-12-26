extends GutTest
## What stalks have cost and paid each player (decisions.md D458):
## `HoldingRecord`'s arithmetic, `PerformanceRules` at every place a holding
## changes, and the figures crossing the wire and a save.
##
## **The guard is the sum.** A match is played with trades drawn at random, and
## at every year end the records must add up to exactly what the player's net
## worth did. A way of changing a holding that forgets the records fails there,
## whichever way it is. Every RNG is seeded.


const START: int = 10000

var _stalkleheads: ContentLibrary
var _base: ContentLibrary


func before_all() -> void:
	_stalkleheads = MatchSetup.load_library(GameMode.Value.STALKLEHEADS)
	_base = MatchSetup.load_library(GameMode.Value.BASE)


# --------------------------------------------------------------- helpers

func _record(cost: int) -> HoldingRecord:
	var record: HoldingRecord = HoldingRecord.new()
	record.book_buy(cost)
	return record


func _authority(mode: GameMode.Value, rng_seed: int, years: int = 12) -> MatchAuthority:
	var settings: GameSettings = GameSettings.new()
	settings.mode = mode
	settings.max_years = years
	settings.player_count = 1
	settings.loans_enabled = true
	settings.starting_cash = START
	settings.rng_seed = rng_seed
	var library: ContentLibrary = _base
	if mode == GameMode.Value.STALKLEHEADS:
		library = _stalkleheads
	return LocalSession.build_authority(settings, library, ["One"])


## A handful of random buys and sales, on margin where the match has it.
func _trade_at_random(authority: MatchAuthority, rng: RandomNumberGenerator) -> void:
	var state: GameState = authority.state
	var player: PlayerState = state.players[0]
	for _trade: int in 8:
		var row: StalkState = state.stalks[rng.randi_range(0, state.stalks.size() - 1)]
		if rng.randi_range(0, 2) > 0:
			authority.buy(player.id, row.id, rng.randi_range(1, 25), true)
		elif player.shares_of(row.id) > 0:
			authority.sell(player.id, row.id, rng.randi_range(1, player.shares_of(row.id)))


## What the records say a player's stalks have made.
func _made(state: GameState, player: PlayerState) -> int:
	var made: int = 0
	for stalk_id: StringName in player.records:
		made += player.records[stalk_id].total_at(PerformanceRules.worth_of(player, state, stalk_id))
	return made


## Everything borrowing has cost: margin and loan interest, and penalties.
func _borrowing_cost(state: GameState, player: PlayerState) -> int:
	var paid: int = 0
	for result: YearResult in state.history:
		var margin: MarginYearChange = result.margin_change_for(player.id)
		if margin != null:
			paid += margin.interest_added
		var loan: LoanYearChange = result.loan_change_for(player.id)
		if loan != null:
			paid += loan.interest_added + loan.penalty_added
	return paid


# ------------------------------------------------------------ the arithmetic

## The worked example of docs/game-rules.md, "What stalks have made you".
func test_the_worked_example() -> void:
	var record: HoldingRecord = HoldingRecord.new()
	record.book_buy(1000)
	record.book_buy(1400)
	record.book_sale(5, 20, 800)
	assert_eq([record.cost, record.sold_gain], [1800, 200], "600 of the cost went with the five")
	# A split doubles the holding and books nothing.
	record.book_dividend(36)
	assert_eq(record.total_at(30 * 151), 2966)


func test_a_sale_takes_its_share_of_the_cost_rounded_down() -> void:
	var record: HoldingRecord = _record(100)
	record.book_sale(1, 3, 40)
	assert_eq([record.cost, record.sold_gain], [67, 7])
	record.book_sale(1, 2, 40)
	assert_eq([record.cost, record.sold_gain], [34, 14])
	record.book_sale(1, 1, 40)
	assert_eq([record.cost, record.sold_gain], [0, 20], "120 received for 100")


func test_a_cost_is_never_zero_while_any_are_held() -> void:
	for held: int in range(2, 40):
		assert_lt(HoldingRecord.share_of_cost(1, held - 1, held), 1, "%d of %d" % [held - 1, held])


func test_a_loss_keeps_what_was_already_made() -> void:
	var record: HoldingRecord = _record(100)
	record.book_dividend(30)
	record.book_loss()
	assert_eq([record.cost, record.sold_gain, record.dividends], [0, -100, 30])
	assert_eq(record.total_at(0), -70)


func test_the_share_of_a_cost_at_the_most_money_there_can_be() -> void:
	var most: int = MoneyRules.CEILING
	@warning_ignore("integer_division")
	var half: int = most / 2
	assert_eq(HoldingRecord.share_of_cost(most, half, most), half)
	var part: int = HoldingRecord.share_of_cost(most - 1, half, most - 3)
	assert_between(part, half - 2, half + 2, "no wrapping round")
	var record: HoldingRecord = _record(most)
	record.book_buy(most)
	assert_eq(record.cost, most, "held at the ceiling")


# ------------------------------------------------------------ whole matches

func test_the_records_add_up_to_what_net_worth_did() -> void:
	var sales: int = 0
	var splits: int = 0
	var bankruptcies: int = 0
	var dividends: int = 0
	var called: int = 0
	var checked: int = 0
	for mode: GameMode.Value in [GameMode.Value.BASE, GameMode.Value.STALKLEHEADS]:
		for match_seed: int in range(1, 13):
			var authority: MatchAuthority = _authority(mode, match_seed)
			var state: GameState = authority.state
			var player: PlayerState = state.players[0]
			var rng: RandomNumberGenerator = StalksFixture.rng(match_seed)
			while not state.is_over:
				var held: Dictionary = player.holdings.duplicate()
				var result: YearResult = authority.advance_year()
				if player.is_bankrupt:
					break
				for stalk_id: StringName in result.split_ids():
					splits += 1 if held.has(stalk_id) else 0
				for stalk_id: StringName in result.bankrupt_ids():
					bankruptcies += 1 if held.has(stalk_id) else 0
				dividends += result.dividends[player.id]
				for change: MarginYearChange in result.margin_changes:
					called += change.forced_sales.size()
				var what: String = "%s seed %d year %d" % [GameMode.label(mode), match_seed, state.year]
				var expected: int = player.net_worth - START + _borrowing_cost(state, player)
				assert_eq(_made(state, player), expected, what)
				checked += 1
				_trade_at_random(authority, rng)
				assert_eq(_made(state, player), expected, "%s, after trading" % what)
			for record: HoldingRecord in player.records.values():
				sales += 1 if record.sold_gain != 0 else 0
	# The matches went through what they are here to check.
	assert_gt(checked, 100, "years")
	assert_gt(sales, 0, "sales")
	assert_gt(splits, 0, "splits held through")
	assert_gt(bankruptcies, 0, "bankruptcies held through")
	assert_gt(dividends, 0, "dividends")
	assert_gt(called, 0, "margin calls sold for")


func test_a_years_figures_are_the_change_in_the_totals() -> void:
	var authority: MatchAuthority = _authority(GameMode.Value.STALKLEHEADS, 777)
	var state: GameState = authority.state
	var player: PlayerState = state.players[0]
	var rng: RandomNumberGenerator = StalksFixture.rng(5)
	authority.advance_year()
	assert_true(state.latest_result().stalks_years.is_empty(), "nothing bought yet")
	var made: int = 0
	for _year: int in 6:
		_trade_at_random(authority, rng)
		var year: YearResult.StalksYear = authority.advance_year().stalks_years[player.id]
		assert_eq(year.gain, _made(state, player) - made)
		made = _made(state, player)
		assert_eq(year.worth, TradeRules.holdings_value(player, state))
		var cost: int = 0
		var last_year: int = 0
		for record: HoldingRecord in player.records.values():
			cost += record.cost
			last_year += record.last_year
		assert_eq([year.cost, year.gain], [cost, last_year])


func test_a_margin_wipe_out_is_a_sale_at_the_closing_prices() -> void:
	var authority: MatchAuthority = _authority(GameMode.Value.STALKLEHEADS, 3)
	authority.advance_year()
	var state: GameState = authority.state
	var player: PlayerState = state.players[0]
	var row: StalkState = state.stalk_by_id(state.market.companies[0].id)
	assert_eq(authority.buy(player.id, row.id, 10), "")
	var paid: int = row.price * 10
	player.cash = 0
	player.margin_owed = row.price * 100
	MarginRules.year_end(player, state)
	assert_true(player.is_bankrupt, "set-up: wiped out")
	var record: HoldingRecord = player.records[row.id]
	assert_eq([record.cost, record.sold_gain], [0, 0], "sold at the price paid, %d" % paid)


func test_a_third_missed_loan_payment_loses_every_cost() -> void:
	var state: GameState = StalksFixture.make_state_with_loans()
	var player: PlayerState = state.players[0]
	TradeRules.apply_buy(player, state.stalks[1], 5)
	TradeRules.apply_buy(player, state.stalks[2], 5)
	var costs: Array[int] = [player.records[state.stalks[1].id].cost, player.records[state.stalks[2].id].cost]
	StalksFixture.give_loan(player, 1000)
	# The year the loan is taken is never a miss, so the third is year four.
	for _year: int in 4:
		LoanRules.process_year_end(player)
	assert_true(player.is_bankrupt, "set-up: defaulted")
	assert_eq(player.records[state.stalks[1].id].sold_gain, -costs[0])
	assert_eq(player.records[state.stalks[2].id].sold_gain, -costs[1])


# --------------------------------------------------------- the wire and saves

func _played() -> MatchAuthority:
	var authority: MatchAuthority = _authority(GameMode.Value.STALKLEHEADS, 777)
	var rng: RandomNumberGenerator = StalksFixture.rng(9)
	authority.advance_year()
	for _year: int in 5:
		_trade_at_random(authority, rng)
		authority.advance_year()
	return authority


func test_a_save_brings_every_figure_back() -> void:
	var authority: MatchAuthority = _played()
	var state: GameState = authority.state
	var data: Dictionary = SaveGame.record(
		state, authority.rng_state(), authority.draw_record(), &"p0", SaveGame.KIND_SINGLE, "a", 1
	)
	var loaded: SaveGame.Loaded = SaveGame.restore(bytes_to_var(var_to_bytes(data)), _stalkleheads)
	assert_eq(loaded.problem, "")
	assert_gt(state.players[0].records.size(), 3, "there is something to bring back")
	assert_eq(StateSync.encode_player(loaded.state.players[0]), StateSync.encode_player(state.players[0]))
	for index: int in state.history.size():
		assert_eq(
			StateSync.encode_year_result(loaded.state.history[index]).get("stalks_years"),
			StateSync.encode_year_result(state.history[index]).get("stalks_years"),
			"year %d" % (index + 1),
		)
	assert_true(StateSync.encode_year_result(state.history[5]).has("stalks_years"))


## What a player has never bought is not sent, so a match where nobody has
## bought anything has the snapshot it always had.
func test_nothing_is_sent_before_the_first_buy() -> void:
	var authority: MatchAuthority = _authority(GameMode.Value.BASE, 4)
	authority.advance_year()
	assert_false(StateSync.encode_player(authority.state.players[0]).has("records"))
	assert_false(StateSync.encode_year_result(authority.state.latest_result()).has("stalks_years"))


func test_a_match_from_before_the_records_counts_from_todays_price() -> void:
	var authority: MatchAuthority = _played()
	var data: Dictionary = StateSync.encode_state(authority.state)
	(data["players"][0] as Dictionary).erase("records")
	var state: GameState = GameState.new(null)
	assert_eq(StateSync.apply_state(state, data, _stalkleheads), "")
	var player: PlayerState = state.players[0]
	assert_true(player.records.is_empty(), "a client shows none rather than guessing")
	LocalSession.resume_authority(state, _stalkleheads, 0, {})
	assert_eq(player.records.size(), player.held_stalk_ids().size())
	for stalk_id: StringName in player.held_stalk_ids():
		assert_eq(player.records[stalk_id].cost, PerformanceRules.worth_of(player, state, stalk_id))


func test_a_malformed_record_is_left_out() -> void:
	var player: PlayerState = PlayerState.new(&"p0")
	var good: Array = [PackedStringArray(["c"]), PackedInt32Array([5, 4, 3, 2, 1])]
	StateSync.apply_player(player, {"id": "p0", "records": good})
	assert_eq(player.records.keys(), [&"c"])
	assert_eq(player.records[&"c"].last_year, 1)
	for bad: Variant in [
		7, [], {"a": 1}, [PackedStringArray(["c"])], [PackedStringArray(["c"]), "x"],
		[PackedStringArray(["c", "d"]), PackedInt32Array([5, 4, 3, 2, 1])], [["c"], [1, 2, 3, 4, 5]],
	]:
		StateSync.apply_player(player, {"id": "p0", "records": bad})
		assert_true(player.records.is_empty(), str(bad))
