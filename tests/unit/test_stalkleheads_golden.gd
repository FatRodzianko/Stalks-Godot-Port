extends GutTest
## The StalkleHeads golden trace: one seeded match, recorded and pinned.
##
## `test_golden_history.gd` does this for the base game. This file does the
## same for StalkleHeads, which had none (docs/test-audit.md, StalkleHeads
## economy gap 1). Every other StalkleHeads determinism test runs a match twice
## in the same build and compares the two. A change that moves every match the
## same way - a draw taken in a different order, a rounding changed in the
## price identity, the desk trading one share more - passes all of them. It
## fails this one.
##
## It plays one 10-year StalkleHeads match, seed `SEED`, with margin on and two
## scripted players, through the code a real match uses
## (`LocalSession.build_authority` and `MatchAuthority`). It writes down every
## year as plain text, hashes the text, and compares the hash with
## `GOLDEN_HASH` below.
##
## **What the record pins**, every year: the mood, the market news drawn (its
## id only), whether a squeeze fired and on whom, the flagged companies, the
## index level; per company the price before and after, the base and event
## deltas, split and bankruptcy, the regime, the growth roll, revenue and
## profit (whole numbers), shares outstanding, dividend per share, the flow it
## was priced on and the desk's net shares; each industry's roll; each NPC
## trader's cash; per player cash, net worth, margin owed, margin call and
## holdings, and the year's margin change; the standings and the winners. The
## scripted actions, and whether each was allowed, are recorded too.
##
## **What it deliberately leaves out: the shipped news.** The market news moves
## prices (D209), and drawing it takes a number from the match's random stream,
## so which market news exists changes every later year. The shipped news books
## are added to all the time (D320). Pinned on them, this hash would break each
## time a headline was written. So the match runs on `_scratch_news()`, four
## market news lines built here, and no other news at all. Company news,
## industry reports, whispers and chatter move no price and draw nothing from
## the match's stream, so leaving them out costs the trace nothing. Display
## text (headlines, names, mood labels) is not recorded either.
##
## **What it does take from the shipped content:** the companies, industries,
## NPC traders, the bond and index rows, and the squeeze template
## (src/data/companies, industries, traders, stalks, squeeze). Those are the
## economy, so editing a company's numbers or adding a trader changes the hash,
## as editing a stalk changes the base game's.
##
## **The hash should break only when a StalkleHeads economy rule changes on
## purpose** - the price identity, the regimes, the desk, the squeeze, margin,
## the order of the draws - or when the shipped companies, industries or
## traders above are edited. Adding news never should.
##
## **If it fails:**
##   1. Do not just paste in the new hash. First find out what changed.
##      The failure message names a file holding the full record of this run.
##      Check out the last commit where the test passed, change one digit of
##      `GOLDEN_HASH` there so it writes its record too, run it, and diff the
##      two record files. The first differing line is the first year and
##      the first thing that moved.
##   2. If the change was NOT intended, it is a bug. Fix the code, not the hash.
##   3. If it WAS intended, re-pinning is a decision: update `GOLDEN_HASH` and
##      add an entry to docs/decisions.md saying which rule or content changed
##      and why every StalkleHeads match was allowed to move.
##
## Players and their scripts:
##   p0 "the borrower" - in year 1 buys as much meowly as margin allows and
##                       holds it. Meowly falls and a year end wipes the
##                       account out. In year 6 it would sell what it still
##                       held and repay what it could; after the wipe-out
##                       there is nothing to do.
##   p1 "the rotator"  - every third year sells everything and puts half its
##                       cash into one company, cycling through the board; buys
##                       ten of the index in year 2.


## sha256 of the canonical record. Change only by the procedure above.
const GOLDEN_HASH: String = "e83203d46ce711caa57c9b09bc7175550afaec89089b40f17e911bdc0882db2c"

## Chosen, not arbitrary: the match has to contain a short squeeze and wipe
## the borrower out exactly once (`_assert_the_match_exercised_everything`).
## A change to the economy can leave a seed's match without one of them, and
## the seed then moves to the next one whose match has both, with a split and
## a bankruptcy as well: 20261203 until the index moved by value (decisions.md
## D383), 20261207 until a year in DISTRESS cost revenue (D384), 20261212
## until the growth bands rose a point (D386), 20261213 until the market
## tide (D387).
const SEED: int = 20261214
const MAX_YEARS: int = 10
## Written only when the hash differs, in this run's own folder
## (`tests/fixtures/test_run_setup.gd`), which is kept for a day after the run.
## It holds no player data.
const RECORD_FILE: String = "stalkleheads_golden_record.txt"


func test_a_stalkleheads_match_plays_out_as_recorded() -> void:
	var library: ContentLibrary = FixedContent.stalkleheads()
	assert_true(library.is_valid(), "the shipped content must load clean")
	var authority: MatchAuthority = LocalSession.build_authority(
		_settings(), library, ["Borrower", "Rotator"] as Array[String]
	)
	var state: GameState = authority.state
	var scratch: NewsContent = _scratch_news()
	state.market.news = scratch

	var lines: PackedStringArray = PackedStringArray()
	lines.append("seed=%d max_years=%d margin=%d" % [SEED, MAX_YEARS, int(state.settings.margin_enabled)])

	var advances: int = 0
	while not state.is_over and advances < StalksFixture.LOOP_CAP:
		if state.is_trading_open():
			_act(authority, lines)
		var result: EarningsYearResult = authority.advance_year() as EarningsYearResult
		_record_year(state, result, lines)
		advances += 1

	var record: String = "\n".join(lines)
	var hash_value: String = record.sha256_text()
	var record_path: String = ""
	if hash_value != GOLDEN_HASH:
		record_path = _write_record(record)

	assert_true(state.is_over, "the match should end")
	assert_eq(state.year, MAX_YEARS + 1, "a 10-year match settles into year 11")
	assert_same(state.market.news, scratch, "the match ran on the scratch news, not the shipped books")
	_assert_the_match_exercised_everything(state)

	assert_eq(hash_value, GOLDEN_HASH,
		"Every StalkleHeads match changed. Full record of this run: %s. Read the header of this file before touching GOLDEN_HASH."
		% ProjectSettings.globalize_path(record_path))


# ------------------------------------------------------------------ the match

func _settings() -> GameSettings:
	var settings: GameSettings = GameSettings.new()
	settings.mode = GameMode.Value.STALKLEHEADS
	settings.max_years = MAX_YEARS
	settings.player_count = 2
	settings.starting_cash = 10000
	# The lobby's Loans switch, which this mode turns into a margin account
	# (D265, `MatchSetup.apply_mode_rules`).
	settings.loans_enabled = true
	settings.rng_seed = SEED
	return settings


## Four market news lines, and nothing else. Between them: a company, an
## industry, a line with no target, both moods and one move band, so the draw
## has a real choice to make most years.
func _scratch_news() -> NewsContent:
	var content: NewsContent = NewsContent.new()
	content.market_news = [
		StalksFixture.make_market_news(&"golden_lift", &"springfield", 15, NewsBands.Mood.BULL),
		StalksFixture.make_market_news(
			&"golden_slump", &"", -10, NewsBands.Mood.BEAR, NewsBands.Move.ANY, &"tech"
		),
		StalksFixture.make_market_news(&"golden_quiet"),
		StalksFixture.make_market_news(
			&"golden_rally", &"", 8, NewsBands.Mood.ANY, NewsBands.Move.UP, &"energy"
		),
	] as Array[MarketNews]
	return content


## The scripted actions for the current trading year. Every action goes
## through `MatchAuthority`, which validates it and records the trade as next
## year's flow, as a real request does.
func _act(authority: MatchAuthority, lines: PackedStringArray) -> void:
	var state: GameState = authority.state
	var year: int = state.year
	var borrower: PlayerState = state.player_by_id(&"p0")
	var rotator: PlayerState = state.player_by_id(&"p1")

	if year == 1:
		var meowly: StalkState = state.stalk_by_id(&"meowly")
		var most: int = MarginRules.max_affordable_on_margin(borrower, meowly, state)
		_verdict(lines, "p0 buy meowly %d" % most, authority.buy(&"p0", &"meowly", most, true))
	if year == 6:
		var held: int = borrower.shares_of(&"meowly")
		if held > 0:
			_verdict(lines, "p0 sell meowly %d" % held, authority.sell(&"p0", &"meowly", held))
		var repay: int = mini(MarginRules.most_repayable(borrower), borrower.cash)
		if repay > 0:
			_verdict(lines, "p0 repay %d" % repay, authority.repay_margin(&"p0", repay))

	if year % 3 == 1:
		for stalk_id: String in _sorted_holdings(rotator):
			var shares: int = rotator.shares_of(StringName(stalk_id))
			_verdict(lines, "p1 sell %s %d" % [stalk_id, shares], authority.sell(&"p1", StringName(stalk_id), shares))
		var choices: Array[StalkState] = _living_companies(state)
		if not choices.is_empty():
			var target: StalkState = choices[(year * 5) % choices.size()]
			@warning_ignore("integer_division")
			var shares: int = TradeRules.max_affordable(rotator, target) / 2
			_verdict(lines, "p1 buy %s %d" % [target.id, shares], authority.buy(&"p1", target.id, shares))
	if year == 2:
		_verdict(lines, "p1 buy index 10", authority.buy(&"p1", EarningsMarket.INDEX_ID, 10))


func _verdict(lines: PackedStringArray, action: String, refusal: String) -> void:
	var outcome: String = "ok"
	if not refusal.is_empty():
		outcome = "refused"
	lines.append("  T %s %s" % [action, outcome])


## The companies still trading, in board order (id order).
func _living_companies(state: GameState) -> Array[StalkState]:
	var found: Array[StalkState] = []
	for company: CompanyState in state.market.companies:
		var row: StalkState = state.stalk_by_id(company.id)
		if row != null and not row.is_bankrupt:
			found.append(row)
	return found


# ----------------------------------------------------------------- the record

## One year's lines. Every collection is written in a fixed order, and every
## number is an int (floats are truncated with `int()`), so the text is the
## same on every run.
func _record_year(state: GameState, result: EarningsYearResult, lines: PackedStringArray) -> void:
	var market: EarningsMarket = state.market
	var news_id: String = "-"
	if result.market_news != null:
		news_id = String(result.market_news.id)
	var squeeze: String = "-"
	if result.squeezed:
		squeeze = "%s+%d" % [result.squeeze_target(), result.squeeze_spike]
	var flagged: PackedStringArray = PackedStringArray()
	for company_id: StringName in result.short_interest_flagged:
		flagged.append(String(company_id))
	# The mood as a fixed word, not MarketMood.label(), which is display text.
	var mood: String = "BEAR" if result.mood == MarketMood.Value.BEAR else "BULL"
	lines.append("Y%d mood=%s news=%s squeeze=%s flagged=%s index=%d tide=%d(%+d)" % [
		result.year, mood, news_id, squeeze, ",".join(flagged), int(market.fund_level),
		int(market.tide), result.tide_roll,
	])

	var industry_ids: Array[String] = []
	for industry_id: StringName in result.industry_rolls:
		industry_ids.append(String(industry_id))
	industry_ids.sort()
	for industry_id: String in industry_ids:
		lines.append("  I %s roll=%d" % [industry_id, result.industry_rolls[StringName(industry_id)]])

	var desk_net: Dictionary[StringName, int] = {}
	if result.desk != null:
		desk_net = result.desk.net_shares
	for change: StalkYearChange in _sorted_changes(result):
		var line: String = "  S %s %d>%d base=%d event=%d split=%d bankrupt=%d desk=%d" % [
			change.stalk_id, change.price_before, change.price_after, change.base_delta,
			change.event_delta, int(change.did_split), int(change.went_bankrupt),
			desk_net.get(change.stalk_id, 0),
		]
		var company: CompanyState = market.company_by_id(change.stalk_id)
		if company != null:
			line += " regime=%d roll=%d revenue=%d profit=%d shares=%d dps=%d flow=%d" % [
				int(company.regime), result.growth_rolls.get(company.id, 0),
				int(company.revenue), int(company.profit), company.shares_outstanding,
				result.dividend_tenths.get(company.id, 0),
				result.net_shares_priced.get(company.id, 0),
			]
		lines.append(line)

	for trader: NpcTraderState in market.desk.traders:
		lines.append("  N %s cash=%d" % [trader.id, trader.cash])

	for player: PlayerState in state.players:
		lines.append("  P %s cash=%d nw=%d reported=%d owed=%d call=%d holdings=%s" % [
			player.id, player.cash, player.net_worth,
			result.net_worths.get(player.id, -1), player.margin_owed,
			int(player.margin_call), _holdings_text(player),
		])
		var margin: MarginYearChange = result.margin_change_for(player.id)
		if margin != null:
			lines.append("  M %s %d>%d interest=%d in_call=%d equity=%d wiped=%d forced=%d" % [
				player.id, margin.owed_before, margin.owed_after, margin.interest_added,
				int(margin.in_call), margin.equity_percent, int(margin.wiped_out),
				margin.forced_sales.size(),
			])

	var ranking: PackedStringArray = PackedStringArray()
	for player_id: StringName in result.rankings:
		ranking.append(String(player_id))
	var winners: PackedStringArray = PackedStringArray()
	for player_id: StringName in result.winners:
		winners.append(String(player_id))
	lines.append("  R %s over=%d final=%d winners=%s" % [
		",".join(ranking), int(state.is_over), int(result.is_final_year), ",".join(winners),
	])


func _sorted_changes(result: EarningsYearResult) -> Array[StalkYearChange]:
	var by_id: Dictionary[String, StalkYearChange] = {}
	for change: StalkYearChange in result.stalk_changes:
		by_id[String(change.stalk_id)] = change
	var ids: Array[String] = []
	ids.assign(by_id.keys())
	ids.sort()
	var sorted: Array[StalkYearChange] = []
	for stalk_id: String in ids:
		sorted.append(by_id[stalk_id])
	return sorted


func _holdings_text(player: PlayerState) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for stalk_id: String in _sorted_holdings(player):
		parts.append("%s:%d" % [stalk_id, player.shares_of(StringName(stalk_id))])
	if parts.is_empty():
		return "-"
	return ",".join(parts)


func _sorted_holdings(player: PlayerState) -> Array[String]:
	var ids: Array[String] = []
	for stalk_id: StringName in player.held_stalk_ids():
		ids.append(String(stalk_id))
	ids.sort()
	return ids


func _write_record(record: String) -> String:
	var path: String = UserSettings.file_path.get_base_dir().path_join(RECORD_FILE)
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return path
	file.store_string(record)
	file.close()
	return path


# ------------------------------------------------- the match did what it claims

## A hash guards only what the match reaches. These keep the script honest: if
## an edit to it stops the borrower borrowing, say, the test says so rather
## than quietly guarding less.
func _assert_the_match_exercised_everything(state: GameState) -> void:
	var news_drawn: int = 0
	var desk_trades: int = 0
	var margin_years: int = 0
	var bears: int = 0
	var squeezes: int = 0
	var wipe_outs: int = 0
	for year_result: YearResult in state.history:
		var result: EarningsYearResult = year_result as EarningsYearResult
		if result.market_news != null:
			news_drawn += 1
		if result.desk != null and not result.desk.net_shares.is_empty():
			desk_trades += 1
		if result.margin_change_for(&"p0") != null and result.margin_change_for(&"p0").owed_before > 0:
			margin_years += 1
		if result.mood == MarketMood.Value.BEAR:
			bears += 1
		if result.squeezed:
			squeezes += 1
		for change: MarginYearChange in result.margin_changes:
			if change.wiped_out:
				wipe_outs += 1

	assert_true(state.settings.margin_enabled, "the match should have margin accounts")
	assert_gt(news_drawn, 0, "the match should draw scratch market news")
	assert_gt(desk_trades, 0, "the NPC desk should trade")
	assert_gt(margin_years, 0, "the borrower should carry margin into a year end")
	assert_gt(bears, 0, "the match should include a bear year")
	assert_gt(squeezes, 0, "the match should include a short squeeze")
	assert_eq(wipe_outs, 1, "the borrower should be wiped out exactly once")
	assert_false(state.latest_result().winners.is_empty(), "the final year names a winner")
