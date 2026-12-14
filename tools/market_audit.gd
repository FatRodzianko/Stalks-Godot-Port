extends SceneTree
## The measurements behind docs/stalkleheads-market-audit.md: how StalkleHeads
## prices behave over many seeded matches, counted from the game's own year
## resolver. A tool, not part of the game; it changes nothing.
##
## Each match is the shipped companies and NPC desk with no players, and the
## market news made even (every company the same five lines), as the balance
## studies use (docs/stalkleheads-tuning.md, "Market news coverage").
##
##   <godot> --headless --path . --script res://tools/market_audit.gd -- --seeds=300 --years=10
##
## Options: --seeds=N (default 300), --years=N (default 10),
## --market-news=shipped|even|none (default even), and the cheap-stock rules
## of the study, as the balance tool takes them (tools/balance/levers.gd):
## --news-percent, --distress-margin=F, --fail-below=N,
## --growth-shift=N, --distress-shift=N,
## --distress-years-fail=N, --reverse-split-below=N, --distress-drain=N,
## --collapse-chance=N, --distress-loss=N, and --tide=N (the market tide's
## swing; 0 is no tide, for comparing with the game as it was before D387).

const BalanceMatch := preload("res://tools/balance/balance_match.gd")
const Levers := preload("res://tools/balance/levers.gd")
const LeverYear := preload("res://tools/balance/lever_year.gd")

## Crash and surge edges, in percent, at which the five-band tables are
## counted (decisions.md D401). DOWN, FLAT and UP keep NewsSelector's +/-3.
const BAND_EDGES: Array[int] = [15, 20, 25, 30, 35, 40, 50]
const PRICE_BANDS: Array[int] = [5, 10, 25, 50, 100, 200, 1000000]
const BAND_NAMES: Array[String] = ["1-5", "6-10", "11-25", "26-50", "51-100", "101-200", "201+"]


class CompanyTally:
	extends RefCounted
	var returns: Array[float] = []
	var best: int = 0
	var worst: int = 0
	var failed: int = 0


func _init() -> void:
	var seeds: int = 300
	var years: int = 10
	var news_mode: StringName = &"even"
	var levers: Levers = Levers.new()
	for argument: String in OS.get_cmdline_user_args():
		var parts: PackedStringArray = argument.split("=")
		if parts.size() == 1:
			parts.append("")
		match parts[0]:
			"--news-percent":
				levers.news_percent = true
			"--distress-years-fail":
				levers.distress_years_fail = parts[1].to_int()
			"--distress-drain":
				levers.distress_drain = parts[1].to_int()
			"--distress-loss":
				levers.distress_loss = parts[1].to_int()
			"--collapse-chance":
				levers.collapse_chance = parts[1].to_int()
			"--reverse-split-below":
				levers.reverse_split_below = parts[1].to_int()
			"--growth-shift":
				levers.growth_shift = parts[1].to_int()
			"--distress-shift":
				levers.distress_shift = parts[1].to_int()
			"--distress-margin":
				levers.distress_margin = parts[1].to_float()
			"--fail-below":
				levers.fail_below = parts[1].to_int()
			"--tide":
				levers.tide_swing = parts[1].to_int()
			"--seeds":
				seeds = parts[1].to_int()
			"--years":
				years = parts[1].to_int()
			"--market-news":
				news_mode = StringName(parts[1])
	var library: ContentLibrary = ContentLibrary.load_from()
	library.load_fundamentals()

	var rows: int = 0
	# News dollars against the price they land on.
	var news_rows: int = 0
	var news_by_band: Array[int] = []
	var news_share_by_band: Array[float] = []
	var rows_by_band: Array[int] = []
	var abs_move_by_band: Array[float] = []
	var zero_div_by_band: Array[int] = []
	var payer_rows_by_band: Array[int] = []
	for band: int in PRICE_BANDS.size():
		news_by_band.append(0)
		news_share_by_band.append(0.0)
		rows_by_band.append(0)
		abs_move_by_band.append(0.0)
		zero_div_by_band.append(0)
		payer_rows_by_band.append(0)
	var news_over_quarter: int = 0
	# Bankruptcies and what tipped them.
	var failures: int = 0
	var failed_by_news: int = 0
	var failed_by_old_news: int = 0
	var failed_otherwise: int = 0
	var failed_price_before: Array[int] = []
	# What a company priced 1-5, or 6-10, did the next year: failed, fell,
	# held, rose, doubled or more. And its moves, for the average.
	var next_year: Array[Array] = [[0, 0, 0, 0, 0], [0, 0, 0, 0, 0]]
	var next_moves: Array[Array] = [[], []]
	var failed_regime: Dictionary[int, int] = {}
	# Dividends.
	var owed: float = 0.0
	var paid_total: float = 0.0
	var payer_rows: int = 0
	var payer_zero: int = 0
	var yields: Array[float] = []
	var index_yield_by_year: Array[float] = []
	var company_yield_by_year: Array[float] = []
	for y: int in years:
		index_yield_by_year.append(0.0)
		company_yield_by_year.append(0.0)
	var index_splits: int = 0
	var reverse_splits: int = 0
	var failed_above_ten: int = 0
	# Limits.
	var clamped: int = 0
	# Sizes of moves.
	var doubled: int = 0
	var halved: int = 0
	var moves: Array[float] = []
	var by_regime_sum: Dictionary[int, float] = {}
	var by_regime_count: Dictionary[int, int] = {}
	var entered_sum: Dictionary[int, float] = {}
	var entered_count: Dictionary[int, int] = {}
	# The year after news, and the year after a move.
	var after_bad_news: Array[float] = []
	var after_good_news: Array[float] = []
	var after_no_news: Array[float] = []
	var up_after_up: int = 0
	var after_up: int = 0
	var up_after_down: int = 0
	var after_down: int = 0
	# Share counts.
	var desk_rows: int = 0
	var desk_over: int = 0
	var desk_max_ratio: float = 0.0
	var short_over_half: int = 0
	# Squeezes.
	var squeeze_lifts: Array[float] = []
	var squeeze_drops: Array[float] = []
	# The index with and without the companies priced 10 or under.
	var index_gap: float = 0.0
	var index_gap_years: int = 0
	var index_gap_big: int = 0
	var mood_flipped: int = 0
	# The index's price move over the match, as the game computes it and as
	# it would be from only the companies priced over 10 at the year's start.
	var index_growth: Array[float] = []
	var index_posted: Array[float] = []
	var index_growth_dear: Array[float] = []
	# Splits.
	var splits: int = 0
	# The end of the match.
	var final_prices: Array[int] = []
	var alive_at_end: int = 0
	var index_finals: Array[float] = []
	var mean_company_finals: Array[float] = []
	var bull_years: int = 0
	var all_years: int = 0
	# The band the year's index move falls in (NewsBands.Move), which is what
	# market news is chosen by.
	var index_bands: Dictionary[int, int] = {}
	# Every move company news, industry reports and market news are chosen
	# by, for the five-band tables at each edge in BAND_EDGES.
	var index_moves: Array[float] = []
	var company_moves: Array[float] = []
	var industry_moves: Array[float] = []
	# The EARNINGS line's phrase for a company in DISTRESS: as it is, and as
	# it was before the expectation counted the year's loss (D391).
	var distress_rows: int = 0
	var distress_cheap_rows: int = 0
	var phrase_now: Dictionary[int, int] = {}
	var phrase_before: Dictionary[int, int] = {}
	var phrase_changed: int = 0
	var phrase_changed_cheap: int = 0
	var tallies: Dictionary[StringName, CompanyTally] = {}
	for profile: CompanyProfile in library.companies:
		tallies[profile.id] = CompanyTally.new()

	for match_seed: int in seeds:
		var settings: GameSettings = GameSettings.new()
		settings.max_years = years
		settings.rng_seed = match_seed
		var state: GameState = EarningsMarket.new_game_state(library, settings)
		if news_mode != &"shipped":
			state.market.news = BalanceMatch._news_with(library, news_mode)
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = match_seed
		var resolver: LeverYear = LeverYear.new(levers, library.short_squeeze)
		resolver.open_match(state, rng)
		var market: EarningsMarket = state.market
		var index_row: StalkState = state.stalk_by_id(EarningsMarket.INDEX_ID)
		var index_units: float = 1.0
		var level_all: float = 100.0
		var level_dear: float = 100.0
		var index_income: float = 0.0
		var income: Dictionary[StringName, float] = {}
		var last_hit: Dictionary[StringName, int] = {}
		var last_move: Dictionary[StringName, float] = {}
		for company: CompanyState in market.companies:
			income[company.id] = 0.0
		for y: int in years:
			var regime_before: Dictionary[StringName, int] = {}
			var premium_before: Dictionary[StringName, int] = {}
			for company: CompanyState in market.companies:
				regime_before[company.id] = int(company.regime)
				premium_before[company.id] = company.squeeze_premium
			var result: EarningsYearResult = resolver.advance_year(state, rng)
			all_years += 1
			var index_band: int = int(NewsSelector.market_move_band(result.index_move_percent))
			index_bands[index_band] = index_bands.get(index_band, 0) + 1
			index_moves.append(result.index_move_percent)
			for moved_id: StringName in result.regimes:
				company_moves.append(NewsSelector.company_move_percent(result, moved_id))
			for industry_id: StringName in result.industry_performance:
				industry_moves.append(result.industry_performance[industry_id])
			for company_id: StringName in result.regimes:
				if result.regimes[company_id] != EarningsRegime.Value.DISTRESS:
					continue
				var reported: CompanyState = result.companies_after.get(company_id, null)
				var its_ledger: PriceLedger = result.ledger_for(company_id)
				if reported == null or its_ledger == null:
					continue
				var payout: int = reported.profile.payout_policy_percent
				var now: int = int(NewsSelector.surprise_band(
					reported.revenue_growth_percent,
					NewsSelector.expected_growth(EarningsRegime.Value.DISTRESS, payout, years, its_ledger.price_before),
				))
				var before: int = int(NewsSelector.surprise_band(
					reported.revenue_growth_percent,
					NewsSelector.expected_growth(EarningsRegime.Value.DISTRESS, payout, years),
				))
				var cheap: bool = its_ledger.price_before <= 10
				distress_rows += 1
				distress_cheap_rows += int(cheap)
				phrase_now[now] = phrase_now.get(now, 0) + 1
				phrase_before[before] = phrase_before.get(before, 0) + 1
				if now != before:
					phrase_changed += 1
					phrase_changed_cheap += int(cheap)
			if result.mood == MarketMood.Value.BULL:
				bull_years += 1
			var yield_sum: float = 0.0
			var yield_count: int = 0
			var cheap_sum: float = 0.0
			var cheap_count: int = 0
			var dear_sum: float = 0.0
			var dear_count: int = 0
			var ended_at: Dictionary[StringName, int] = {}
			for change: StalkYearChange in result.stalk_changes:
				ended_at[change.stalk_id] = change.price_after
				if change.stalk_id == EarningsMarket.INDEX_ID and change.did_split:
					index_splits += 1
					index_units *= 2.0
			for company_id: StringName in result.ledgers:
				var ledger: PriceLedger = result.ledgers[company_id]
				var company: CompanyState = market.company_by_id(company_id)
				var was: int = ledger.price_before
				if was <= 0:
					continue
				rows += 1
				var band: int = _band(was)
				rows_by_band[band] += 1
				var row: StalkState = state.stalk_by_id(company_id)
				var failed: bool = row.is_bankrupt
				var move: float = -100.0
				if not failed:
					move = 100.0 * float(ledger.price_after - was) / float(was)
				moves.append(move)
				if was <= 10:
					cheap_sum += move
					cheap_count += 1
				else:
					dear_sum += move
					dear_count += 1
				abs_move_by_band[band] += absf(move)
				if was <= 10:
					# The price the year ended on, which a study lever may
					# have moved after the ledger was written.
					var cheap_move: float = -100.0
					if not failed:
						cheap_move = 100.0 * float(ended_at.get(company_id, ledger.price_after) - was) / float(was)
					var outcome: int = 2
					if failed or cheap_move <= -100.0:
						outcome = 0
					elif cheap_move < 0.0:
						outcome = 1
					elif cheap_move >= 100.0:
						outcome = 4
					elif cheap_move > 0.0:
						outcome = 3
					next_year[band][outcome] += 1
					next_moves[band].append(cheap_move)
				if move >= 100.0:
					doubled += 1
				if move <= -50.0:
					halved += 1
				var regime_now: int = int(company.regime)
				by_regime_sum[regime_now] = by_regime_sum.get(regime_now, 0.0) + move
				by_regime_count[regime_now] = by_regime_count.get(regime_now, 0) + 1
				if regime_now != regime_before[company_id]:
					entered_sum[regime_now] = entered_sum.get(regime_now, 0.0) + move
					entered_count[regime_now] = entered_count.get(regime_now, 0) + 1
				# The year after news and after a move.
				if last_move.has(company_id):
					var hit_before: int = last_hit.get(company_id, 0)
					if hit_before < 0:
						after_bad_news.append(move)
					elif hit_before > 0:
						after_good_news.append(move)
					else:
						after_no_news.append(move)
					if last_move[company_id] > 0.0:
						after_up += 1
						if move > 0.0:
							up_after_up += 1
					elif last_move[company_id] < 0.0:
						after_down += 1
						if move > 0.0:
							up_after_down += 1
				last_move[company_id] = move
				last_hit[company_id] = ledger.this_years_event
				# News dollars.
				if ledger.this_years_event != 0:
					news_rows += 1
					news_by_band[band] += 1
					var share: float = 100.0 * absf(float(ledger.this_years_event)) / float(was)
					news_share_by_band[band] += share
					if share >= 25.0:
						news_over_quarter += 1
				# Squeezes.
				var squeeze_move: int = result.squeeze_moves.get(company_id, 0)
				if squeeze_move > 0:
					squeeze_lifts.append(100.0 * float(squeeze_move) / float(was))
				elif squeeze_move < 0:
					squeeze_drops.append(100.0 * float(squeeze_move) / float(was))
				if failed:
					failures += 1
					failed_price_before.append(was)
					if was > 10:
						failed_above_ten += 1
					failed_regime[regime_now] = failed_regime.get(regime_now, 0) + 1
					# The identity's price, at or below 0. Would it have been
					# above 0 without this year's news? Without any news left
					# in it (`event_carry` is kept by `fail`)?
					var landed: int = ledger.price_after
					var dead_at: int = maxi(0, levers.fail_below - 1)
					if landed - ledger.this_years_event > dead_at and ledger.this_years_event < 0:
						failed_by_news += 1
					elif float(landed) - company.event_carry > float(dead_at) and company.event_carry < 0.0:
						failed_by_old_news += 1
					else:
						failed_otherwise += 1
					last_move.erase(company_id)
					continue
				if company.valuation_clamped:
					clamped += 1
				if company.did_split:
					splits += 1
				# Dividends: what the policy owes before truncation, and what is paid.
				var ratio: float = DividendRules.payout_ratio(company.profile.payout_policy_percent, company.regime)
				var due: float = maxf(0.0, company.earnings_per_share() * ratio)
				var paid: int = result.dividend_tenths.get(company_id, 0)
				var shares: float = float(company.shares_outstanding)
				# Paid on the holding (D385): a holder gets what is owed to a
				# tenth, less under a dollar in all.
				var got: float = float(paid) / float(DividendRules.TENTHS)
				owed += due * shares
				paid_total += got * shares
				income[company_id] += got * shares / float(company.profile.shares_outstanding)
				if due > 0.0:
					payer_rows += 1
					var now_band: int = _band(company.price)
					payer_rows_by_band[now_band] += 1
					if got <= 0.0:
						payer_zero += 1
						zero_div_by_band[now_band] += 1
					yields.append(100.0 * got / float(company.price))
					yield_sum += 100.0 * got / float(company.price)
					yield_count += 1
				# The desk's holdings against the shares that exist.
				var held: int = 0
				for trader: NpcTraderState in market.desk.traders:
					held += trader.holdings.get(company_id, 0)
				desk_rows += 1
				var held_ratio: float = float(held) / shares
				desk_max_ratio = maxf(desk_max_ratio, held_ratio)
				if held_ratio > 1.0:
					desk_over += 1
				if float(market.desk.short_interest(company_id)) / shares > 0.5:
					short_over_half += 1
			if cheap_count + dear_count > 0:
				level_all *= (100.0 + (cheap_sum + dear_sum) / float(cheap_count + dear_count)) / 100.0
			if dear_count > 0:
				level_dear *= (100.0 + dear_sum / float(dear_count)) / 100.0
			if cheap_count > 0 and dear_count > 0:
				var with_cheap: float = (cheap_sum + dear_sum) / float(cheap_count + dear_count)
				var without: float = dear_sum / float(dear_count)
				index_gap += absf(with_cheap - without)
				index_gap_years += 1
				if absf(with_cheap - without) >= 5.0:
					index_gap_big += 1
				if (with_cheap > 0.0) != (without > 0.0):
					mood_flipped += 1
			if index_row.has_value():
				var index_paid: float = (
					float(result.dividend_tenths.get(EarningsMarket.INDEX_ID, 0))
					/ float(DividendRules.TENTHS)
				)
				index_yield_by_year[y] += 100.0 * index_paid / float(index_row.price)
				index_income += index_paid * index_units
			if yield_count > 0:
				company_yield_by_year[y] += yield_sum / float(yield_count)
		# The end of the match: each company's total return on a share bought
		# at the start, splits and dividends counted.
		var best_id: StringName = &""
		var worst_id: StringName = &""
		var best_return: float = -INF
		var worst_return: float = INF
		var total: float = 0.0
		for company: CompanyState in market.companies:
			var row: StalkState = state.stalk_by_id(company.id)
			var start: float = float(CompanyState.new(company.profile).price)
			var units: float = float(company.shares_outstanding) / float(company.profile.shares_outstanding)
			var worth: float = float(row.price) * units + income[company.id]
			if row.is_bankrupt:
				tallies[company.id].failed += 1
			else:
				alive_at_end += 1
				final_prices.append(row.price)
			var gained: float = 100.0 * (worth - start) / start
			tallies[company.id].returns.append(gained)
			total += gained
			if gained > best_return:
				best_return = gained
				best_id = company.id
			if gained < worst_return:
				worst_return = gained
				worst_id = company.id
		tallies[best_id].best += 1
		tallies[worst_id].worst += 1
		index_posted.append(float(index_row.price) * index_units - 100.0)
		index_growth.append(level_all - 100.0)
		index_growth_dear.append(level_dear - 100.0)
		reverse_splits += resolver.reverse_splits
		mean_company_finals.append(total / float(market.companies.size()))
		index_finals.append(100.0 * (float(index_row.price) * index_units + index_income - 100.0) / 100.0)

	print("market audit: %d matches of %d years, market news %s, desk only" % [seeds, years, news_mode])
	print("levers: %s" % levers.describe())
	print("company-years %d; bull years %.1f%%" % [rows, 100.0 * bull_years / all_years])
	print("")
	print("THE YEAR'S INDEX MOVE, BY NEWS BAND (share of years)")
	var band_names: Array[String] = ["any", "crash", "down", "flat", "up", "surge"]
	for band: int in range(1, band_names.size()):
		print("  %-6s %5.1f%%" % [band_names[band], 100.0 * index_bands.get(band, 0) / maxi(1, all_years)])
	print("")
	_print_five_bands("THE MARKET INDEX", index_moves)
	_print_five_bands("A COMPANY (its own price move, as company news)", company_moves)
	_print_five_bands("AN INDUSTRY (its performance, as its report)", industry_moves)
	print("EARNINGS LINE OF A COMPANY IN DISTRESS (%d company-years, %d priced 10 or under)" % [
		distress_rows, distress_cheap_rows,
	])
	print("  phrase                     before D391   now")
	var phrases: Array[String] = [
		"any", "far worse than expected", "worse than expected", "as expected",
		"better than expected", "far better than expected",
	]
	for phrase: int in range(1, phrases.size()):
		print("  %-26s %5.1f%%       %5.1f%%" % [
			phrases[phrase],
			100.0 * phrase_before.get(phrase, 0) / maxi(1, distress_rows),
			100.0 * phrase_now.get(phrase, 0) / maxi(1, distress_rows),
		])
	print("  lines whose phrase changed: %.1f%% of all; %.1f%% of those priced 10 or under" % [
		100.0 * phrase_changed / maxi(1, distress_rows),
		100.0 * phrase_changed_cheap / maxi(1, distress_cheap_rows),
	])
	print("")
	print("PRICE BAND    share of company-years   mean |move|   news hits   mean hit as %% of price   payers paying 0")
	for band: int in PRICE_BANDS.size():
		var hit_share: float = 0.0
		if news_by_band[band] > 0:
			hit_share = news_share_by_band[band] / float(news_by_band[band])
		var zero_share: float = 0.0
		if payer_rows_by_band[band] > 0:
			zero_share = 100.0 * zero_div_by_band[band] / float(payer_rows_by_band[band])
		var mean_move: float = 0.0
		if rows_by_band[band] > 0:
			mean_move = abs_move_by_band[band] / float(rows_by_band[band])
		print("  %-8s    %5.1f%%                   %5.1f%%        %5d       %5.1f%%                    %5.1f%%" % [
			BAND_NAMES[band], 100.0 * rows_by_band[band] / float(rows), mean_move, news_by_band[band], hit_share, zero_share,
		])
	print("news: %d hits; %.1f%% of them are a quarter or more of the price they land on" % [news_rows, 100.0 * news_over_quarter / maxf(1.0, news_rows)])
	print("")
	print("BANKRUPTCIES: %d (%.2f a match)" % [failures, float(failures) / seeds])
	print("  alive without this year's news: %d; alive without older news still in the price: %d; neither: %d" % [failed_by_news, failed_by_old_news, failed_otherwise])
	print("  the next year for a cheap company:   failed    fell    held    rose  doubled+   mean move  median  rows")
	for cheap_band: int in 2:
		var seen: int = next_moves[cheap_band].size()
		if seen == 0:
			continue
		var sorted_moves: Array[float] = []
		var move_sum: float = 0.0
		for value: float in next_moves[cheap_band]:
			sorted_moves.append(value)
			move_sum += value
		sorted_moves.sort()
		print("    priced %-5s                     %6.1f%% %6.1f%% %6.1f%% %6.1f%%   %6.1f%%    %+7.0f%% %+6.0f%%  %d" % [
			BAND_NAMES[cheap_band],
			100.0 * next_year[cheap_band][0] / seen, 100.0 * next_year[cheap_band][1] / seen,
			100.0 * next_year[cheap_band][2] / seen, 100.0 * next_year[cheap_band][3] / seen,
			100.0 * next_year[cheap_band][4] / seen, move_sum / seen, sorted_moves[seen / 2], seen,
		])
	failed_price_before.sort()
	if not failed_price_before.is_empty():
		print("  price the year before: median %d, p90 %d, highest %d" % [_at(failed_price_before, 0.5), _at(failed_price_before, 0.9), failed_price_before[-1]])
	var regime_line: String = "  regime in the failing year:"
	for regime: EarningsRegime.Value in EarningsRegime.ALL:
		regime_line += " %s %d" % [EarningsRegime.name_of(regime), failed_regime.get(int(regime), 0)]
	print(regime_line)
	print("")
	print("MOVES")
	moves.sort()
	print("  p5 %.0f%%  p25 %.0f%%  median %.0f%%  p75 %.0f%%  p95 %.0f%%  largest %.0f%%" % [_atf(moves, 0.05), _atf(moves, 0.25), _atf(moves, 0.5), _atf(moves, 0.75), _atf(moves, 0.95), moves[-1]])
	print("  doubled or more in a year: %.2f%% of company-years; lost half or more: %.2f%%" % [100.0 * doubled / float(rows), 100.0 * halved / float(rows)])
	for regime: EarningsRegime.Value in EarningsRegime.ALL:
		var key: int = int(regime)
		print("  in %-8s mean move %+6.1f%% (%d)   in the year it is entered %+6.1f%% (%d)" % [
			EarningsRegime.name_of(regime),
			by_regime_sum.get(key, 0.0) / maxf(1.0, by_regime_count.get(key, 0)), by_regime_count.get(key, 0),
			entered_sum.get(key, 0.0) / maxf(1.0, entered_count.get(key, 0)), entered_count.get(key, 0),
		])
	print("  rose the year after a rise: %.1f%%; rose the year after a fall: %.1f%%" % [100.0 * up_after_up / maxf(1.0, after_up), 100.0 * up_after_down / maxf(1.0, after_down)])
	print("  the year after bad news: mean %+.1f%% median %+.1f%% (%d); after good news: mean %+.1f%% median %+.1f%% (%d); after none: mean %+.1f%% median %+.1f%% (%d)" % [
		_mean(after_bad_news), _median(after_bad_news), after_bad_news.size(),
		_mean(after_good_news), _median(after_good_news), after_good_news.size(),
		_mean(after_no_news), _median(after_no_news), after_no_news.size(),
	])
	print("  years with a company priced 10 or under: %.1f%% of years; in them it moves the index by %.1f points on average, by 5 or more in %.1f%%, and decides the mood in %.1f%%" % [
		100.0 * index_gap_years / float(all_years), index_gap / maxf(1.0, index_gap_years),
		100.0 * index_gap_big / maxf(1.0, index_gap_years), 100.0 * mood_flipped / maxf(1.0, index_gap_years),
	])
	print("")
	print("LIMITS AND SPLITS")
	print("  valuation at a limit (multiple 4 or 30, fair value -40 or 1200): %d company-years" % clamped)
	print("  company splits %.2f a match; index splits %.2f a match; reverse splits %.2f a match" % [float(splits) / seeds, float(index_splits) / seeds, float(reverse_splits) / seeds])
	print("  bankruptcies from a price over 10 the year before: %d (%.2f a match)" % [failed_above_ten, float(failed_above_ten) / seeds])
	print("")
	print("DIVIDENDS")
	print("  paid %.1f%% of what the policies owe; the rest is lost to whole dollars" % [100.0 * paid_total / maxf(1.0, owed)])
	print("  company-years owed something and paid 0: %.1f%%" % [100.0 * payer_zero / maxf(1.0, payer_rows)])
	yields.sort()
	print("  yield of a company owed something: p25 %.1f%%  median %.1f%%  p75 %.1f%%  (the bond pays 1 to 5%%, 3 at rest)" % [_atf(yields, 0.25), _atf(yields, 0.5), _atf(yields, 0.75)])
	var yield_line: String = "  mean yield by year, index / companies:"
	for y: int in years:
		if y < 3 or y == years - 1 or (y + 1) % 5 == 0:
			yield_line += "  y%d %.1f/%.1f" % [y + 1, index_yield_by_year[y] / seeds, company_yield_by_year[y] / seeds]
	print(yield_line)
	print("")
	print("SHARES")
	print("  the desk held more shares than exist in %.1f%% of company-years; most, %.1f times" % [100.0 * desk_over / maxf(1.0, desk_rows), desk_max_ratio])
	print("  short interest over half the shares: %.1f%% of company-years" % [100.0 * short_over_half / maxf(1.0, desk_rows)])
	print("")
	print("SQUEEZES")
	squeeze_lifts.sort()
	squeeze_drops.sort()
	if not squeeze_lifts.is_empty():
		print("  lifts %d: median +%.0f%% of the price, largest +%.0f%%" % [squeeze_lifts.size(), _atf(squeeze_lifts, 0.5), squeeze_lifts[-1]])
	if not squeeze_drops.is_empty():
		print("  ends %d: median %.0f%% of the price, largest %.0f%%" % [squeeze_drops.size(), _atf(squeeze_drops, 0.5), squeeze_drops[0]])
	print("")
	print("THE END OF THE MATCH")
	final_prices.sort()
	var cheap: int = 0
	for price: int in final_prices:
		if price <= 10:
			cheap += 1
	print("  companies alive %.1f of %d; final price p10 %d  median %d  p90 %d; at 10 or under: %.1f%%" % [
		float(alive_at_end) / seeds, library.companies.size(), _at(final_prices, 0.1), _at(final_prices, 0.5), _at(final_prices, 0.9),
		100.0 * cheap / maxf(1.0, final_prices.size()),
	])
	print("  total return, index: mean %+.0f%% median %+.0f%%; mean company: mean %+.0f%% median %+.0f%%" % [
		_mean(index_finals), _median(index_finals), _mean(mean_company_finals), _median(mean_company_finals),
	])
	print("  index as posted: mean %+.0f%% median %+.0f%%" % [_mean(index_posted), _median(index_posted)])
	print("  index by plain average of moves: mean %+.0f%% median %+.0f%%; from only the companies priced over 10 each year: mean %+.0f%% median %+.0f%%" % [
		_mean(index_growth), _median(index_growth), _mean(index_growth_dear), _median(index_growth_dear),
	])
	print("  COMPANY           quality  mean return  median   best in   worst in   failed")
	for profile: CompanyProfile in library.companies:
		var tally: CompanyTally = tallies[profile.id]
		print("  %-16s  %3d      %+6.0f%%     %+6.0f%%   %4.1f%%     %4.1f%%     %4.1f%%" % [
			profile.id, profile.quality, _mean(tally.returns), _median(tally.returns),
			100.0 * tally.best / seeds, 100.0 * tally.worst / seeds, 100.0 * tally.failed / seeds,
		])
	quit()


func _band(price: int) -> int:
	for band: int in PRICE_BANDS.size():
		if price <= PRICE_BANDS[band]:
			return band
	return PRICE_BANDS.size() - 1


func _at(sorted: Array[int], share: float) -> int:
	return sorted[mini(sorted.size() - 1, int(float(sorted.size()) * share))]


func _atf(sorted: Array[float], share: float) -> float:
	return sorted[mini(sorted.size() - 1, int(float(sorted.size()) * share))]


func _mean(values: Array[float]) -> float:
	if values.is_empty():
		return 0.0
	var total: float = 0.0
	for value: float in values:
		total += value
	return total / float(values.size())


func _median(values: Array[float]) -> float:
	if values.is_empty():
		return 0.0
	var sorted: Array[float] = values.duplicate()
	sorted.sort()
	return sorted[sorted.size() / 2]


## The share of `moves` in each of the five news bands, with CRASH and SURGE
## at each edge in BAND_EDGES and FLAT at NewsSelector's +/-3.
func _print_five_bands(title: String, moves: Array[float]) -> void:
	print("%s: FIVE BANDS BY CRASH/SURGE EDGE (%d moves)" % [title, moves.size()])
	print("  edge    crash    down    flat      up   surge   crash+surge")
	for edge: int in BAND_EDGES:
		var counts: Array[int] = [0, 0, 0, 0, 0]
		for move: float in moves:
			if move <= -float(edge):
				counts[0] += 1
			elif move < NewsSelector.FLAT_FROM:
				counts[1] += 1
			elif move <= NewsSelector.FLAT_TO:
				counts[2] += 1
			elif move < float(edge):
				counts[3] += 1
			else:
				counts[4] += 1
		var total: float = float(maxi(1, moves.size()))
		print("  %3d%%  %6.1f%%  %6.1f%%  %6.1f%%  %6.1f%%  %6.1f%%   %6.1f%%" % [
			edge, 100.0 * counts[0] / total, 100.0 * counts[1] / total, 100.0 * counts[2] / total,
			100.0 * counts[3] / total, 100.0 * counts[4] / total, 100.0 * (counts[0] + counts[4]) / total,
		])
	print("")
