class_name PerformanceRules
extends RefCounted
## Keeps every player's `HoldingRecord`s right, whatever happens to a holding
## (decisions.md D458). **Whoever changes a player's stalks tells this too**:
##
## | What happens | Who calls | What is booked |
## |---|---|---|
## | a buy | `TradeRules.apply_buy` | the price paid, borrowed or not |
## | a sale, or a margin call's sale | `TradeRules.apply_sell`, `MarginRules.apply_forced_sale` | the proceeds against their share of the cost |
## | a margin wipe-out | `MarginRules.year_end` | everything sold at the closing prices |
## | a company going bankrupt | both year pipelines | the whole cost, lost |
## | a third missed loan payment | `LoanRules` | every cost, lost |
## | dividends | both year pipelines | what each stalk paid |
## | a split | nobody | nothing: twice the stalks for the same cost |
##
## `tests/unit/test_performance_rules.gd` plays matches through all of them and
## checks that what the records add up to is what the player's net worth did.
##
## Nothing here moves money or a price, and no rule reads a record: the
## figures are for looking at. No state, no randomness, all static.


static func book_buy(player: PlayerState, stalk_id: StringName, paid: int) -> void:
	var record: HoldingRecord = player.records.get(stalk_id)
	if record == null:
		record = HoldingRecord.new()
		player.records[stalk_id] = record
	record.book_buy(paid)


## `count` stalks sold for `proceeds`. **Call before the holding shrinks**: the
## share of the cost that goes with them depends on how many there were.
static func book_sale(player: PlayerState, stalk_id: StringName, count: int, proceeds: int) -> void:
	var record: HoldingRecord = player.records.get(stalk_id)
	if record != null:
		record.book_sale(count, player.shares_of(stalk_id), proceeds)


static func book_loss(player: PlayerState, stalk_id: StringName) -> void:
	var record: HoldingRecord = player.records.get(stalk_id)
	if record != null:
		record.book_loss()


static func book_loss_of_everything(player: PlayerState) -> void:
	for record: HoldingRecord in player.records.values():
		record.book_loss()


static func book_dividend(player: PlayerState, stalk_id: StringName, paid: int) -> void:
	var record: HoldingRecord = player.records.get(stalk_id)
	if record != null:
		record.book_dividend(paid)


## The end of a year, once nothing more can happen in it: works out what each
## stalk made or lost in the year, and writes each player's sums into `result`
## for the PERFORMANCE tab's charts. A player who has never bought anything
## is left out.
static func close_year(state: GameState, result: YearResult) -> void:
	for player: PlayerState in state.players:
		if player.records.is_empty():
			continue
		var year: YearResult.StalksYear = YearResult.StalksYear.new()
		for stalk_id: StringName in player.records:
			var record: HoldingRecord = player.records[stalk_id]
			var worth: int = worth_of(player, state, stalk_id)
			record.close_year(worth)
			year.gain = MoneyRules.plus(year.gain, record.last_year)
			year.cost = MoneyRules.plus(year.cost, record.cost)
			year.worth = MoneyRules.plus(year.worth, worth)
		result.stalks_years[player.id] = year


## What a player's holding of one stalk is worth now.
static func worth_of(player: PlayerState, state: GameState, stalk_id: StringName) -> int:
	var stalk: StalkState = state.stalk_by_id(stalk_id)
	if stalk == null or not stalk.has_value():
		return 0
	return MoneyRules.times(stalk.price, player.shares_of(stalk_id))


## Gives a record to every holding that has none, as if it had been bought at
## today's price. Only a match saved or hosted by a version from before D458
## has any: what was paid was never written down, so it is counted from here.
static func adopt_unrecorded(state: GameState) -> void:
	for player: PlayerState in state.players:
		for stalk_id: StringName in player.held_stalk_ids():
			if not player.records.has(stalk_id):
				book_buy(player, stalk_id, worth_of(player, state, stalk_id))
